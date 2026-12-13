$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
[Console]::InputEncoding = [System.Text.UTF8Encoding]::new($false)

function Read-Entry($prompt) {
    [Console]::Write($prompt)
    $line = [Console]::ReadLine()
    if ($null -eq $line) { return 'q' }
    return $line.Trim().ToLowerInvariant()
}

function Get-Interval($inputText, $first, $last) {
    if ($inputText -eq 'all') { return $first, $last }
    if ($inputText -notmatch '^([0-9]+)(?:\s*-\s*([0-9]+))?$') { return }

    $start = 0
    if (-not [int]::TryParse($Matches[1], [ref]$start)) { return }
    $end = $start
    if ($Matches.ContainsKey(2) -and -not [int]::TryParse($Matches[2], [ref]$end)) { return }
    if ($start -ge $first -and $end -le $last -and $start -le $end) {
        return $start, $end
    }
}

function Get-Selection($inputText, $keys, $count) {
    $choices = @($inputText.ToUpperInvariant() -split '\s*[,\uFF0C]\s*')
    $distinct = @($choices | Sort-Object -Unique)
    if ($choices.Count -ne $count -or $distinct.Count -ne $count) { return }
    foreach ($choice in $distinct) {
        if ($choice -notin $keys) { return }
    }
    return $distinct
}

function Write-Entry($path, $record) {
    $line = ConvertTo-Json -InputObject $record -Compress -Depth 8
    [IO.File]::AppendAllText($path, "$line`n", [System.Text.UTF8Encoding]::new($false))
}

try {
    $dataPath = Join-Path $PSScriptRoot 'data.json'
    $records = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($dataPath))
    if (-not $records.Count) { throw '没有数据。' }
    $first = $records[0].id
    $last = $records[-1].id
    do {
        $inputText = Read-Entry "$first-$last | all | focus | q > "
        if ($inputText -eq 'q') { exit 0 }
        if ($inputText -eq 'focus') {
            $selected = @($records | Where-Object focus)
            break
        }
        $range = @(Get-Interval $inputText $first $last)
        if ($range.Count -ne 2) { continue }
        $selected = @($records | Where-Object { $_.id -ge $range[0] -and $_.id -le $range[1] })
    } until ($selected.Count)

    $total = 0
    $matched = 0
    foreach ($entry in $selected) {
        [Console]::WriteLine("`n$($entry.id)")
        [Console]::WriteLine($entry.text)
        foreach ($item in $entry.items) {
            [Console]::WriteLine("$($item.key). $($item.text)")
        }

        if ($entry.review) {
            if ((Read-Entry 'Enter > ') -eq 'q') { break }
            [Console]::WriteLine($entry.note)
            do {
                $inputText = Read-Entry '已了解 y / 稍后看 n > '
            } until ($inputText -in @('y', 'n', 'q'))
            if ($inputText -eq 'q') { break }
            Write-Entry (Join-Path $PSScriptRoot 'marks.jsonl') ([ordered]@{
                time = [DateTime]::UtcNow.ToString('o')
                id = $entry.id
                done = $inputText -eq 'y'
                note = $entry.note
            })
            continue
        }

        $expected = @($entry.items | Where-Object match | ForEach-Object { $_.key } | Sort-Object)
        if (-not $expected.Count) { throw "$($entry.id) 数据不完整。" }
        $prompt = '> '
        if ($expected.Count -gt 1) { $prompt = "$($expected.Count) 个，用逗号分隔 > " }
        do {
            $inputText = Read-Entry $prompt
            if ($inputText -eq 'q') { break }
            $selection = @(Get-Selection $inputText $entry.items.key $expected.Count)
            if (-not $selection.Count) {
                [Console]::WriteLine("$($entry.items.key -join '/') × $($expected.Count)")
            }
        } until ($selection.Count)
        if ($inputText -eq 'q') { break }

        $total++
        if (($selection -join ',') -eq ($expected -join ',')) {
            $matched++
            [Console]::WriteLine('✓')
            continue
        }
        [Console]::WriteLine("× → $($expected -join ', ')")
        [Console]::WriteLine($entry.note)
        Write-Entry (Join-Path $PSScriptRoot 'notes.jsonl') ([ordered]@{
            time = [DateTime]::UtcNow.ToString('o')
            id = $entry.id
            input = $selection
            reference = $expected
            note = $entry.note
        })
    }
    if ($total) { [Console]::WriteLine("`n$matched/$total") }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
