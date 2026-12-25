$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$archivePath = Join-Path $PSScriptRoot 'Unihan-UCD-latest.zip'
$outputPath = Join-Path $projectRoot 'html\js\kjwk-unihan.js'
$variantOutputPath = Join-Path $projectRoot 'html\js\kjwk-unihan-variants.js'
$records = @{}
$variantRecords = @{}
$officialRadicalVariants = @{}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::OpenRead($archivePath)

function Read-UnihanFile($entryName, $fieldNames) {
	$entry = $archive.GetEntry($entryName)
	$reader = [System.IO.StreamReader]::new($entry.Open(), [System.Text.Encoding]::UTF8)
	try {
		while (($line = $reader.ReadLine()) -ne $null) {
			if ($line.Length -eq 0 -or $line[0] -eq '#') { continue }
			$parts = $line.Split("`t", 3)
			if ($parts.Length -lt 3 -or $parts[1] -notin $fieldNames) { continue }
			$codePoint = [Convert]::ToInt32($parts[0].Substring(2), 16)
			$character = [char]::ConvertFromUtf32($codePoint)
			if (-not $records.ContainsKey($character)) {
				$records[$character] = @{ r = 0; o = ''; k = ''; d = ''; s = 0 }
			}
			$record = $records[$character]
			switch ($parts[1]) {
				'kRSUnicode' {
					if ($record.r -eq 0 -and $parts[2] -match "^(\d+)'{0,3}\.") { $record.r = [int]$Matches[1] }
				}
				'kTotalStrokes' { if ($record.s -eq 0 -and $parts[2] -match '^\d+') { $record.s = [int]$Matches[0] } }
				'kJapaneseOn' { if (-not $record.o) { $record.o = $parts[2] } }
				'kJapaneseKun' { if (-not $record.k) { $record.k = $parts[2] } }
				'kDefinition' { if (-not $record.d) { $record.d = $parts[2] } }
			}
		}
	}
	finally { $reader.Dispose() }
}

function Add-UnihanVariant($source, $target, $type) {
	if (-not $variantRecords.ContainsKey($source)) { $variantRecords[$source] = @{} }
	if (-not $variantRecords.ContainsKey($target)) { $variantRecords[$target] = @{} }
	$variantRecords[$source][($target + '|' + $type)] = @($target, $type)
	$variantRecords[$target][($source + '|' + $type)] = @($source, $type)
}

function Read-UnihanVariants {
	$entry = $archive.GetEntry('Unihan_Variants.txt')
	$reader = [System.IO.StreamReader]::new($entry.Open(), [System.Text.Encoding]::UTF8)
	$variantTypes = @{
		kJapaneseNewVariant = 'japanese'
		kJapaneseOldVariant = 'japanese'
		kTraditionalVariant = 'traditional-simplified'
		kSimplifiedVariant = 'traditional-simplified'
		kSemanticVariant = 'semantic'
		kSpecializedSemanticVariant = 'semantic'
		kZVariant = 'form'
		kSpoofingVariant = 'form'
	}
	try {
		while (($line = $reader.ReadLine()) -ne $null) {
			if ($line.Length -eq 0 -or $line[0] -eq '#') { continue }
			$parts = $line.Split("`t", 3)
			if ($parts.Length -lt 3 -or -not $variantTypes.ContainsKey($parts[1])) { continue }
			$source = [char]::ConvertFromUtf32([Convert]::ToInt32($parts[0].Substring(2), 16))
			foreach ($match in [regex]::Matches($parts[2], 'U\+([0-9A-Fa-f]+)')) {
				$target = [char]::ConvertFromUtf32([Convert]::ToInt32($match.Groups[1].Value, 16))
				if ($target -ne $source) { Add-UnihanVariant $source $target $variantTypes[$parts[1]] }
			}
		}
	}
	finally { $reader.Dispose() }
}

function Read-OfficialRadicalVariants {
	$radicalPath = Join-Path $PSScriptRoot 'CJKRadicals-18.0.0.txt'
	foreach ($line in [System.IO.File]::ReadLines($radicalPath)) {
		if ($line.Length -eq 0 -or $line[0] -eq '#') { continue }
		$parts = $line.Split(';')
		if ($parts.Length -lt 3 -or $parts[0].Trim() -notmatch '^(\d+)\x27+') { continue }
		$id = [int]$Matches[1]
		if (-not $officialRadicalVariants.ContainsKey($id)) { $officialRadicalVariants[$id] = @{} }
		foreach ($hex in @($parts[1].Trim(), $parts[2].Trim())) {
			if (-not $hex) { continue }
			$form = [char]::ConvertFromUtf32([Convert]::ToInt32($hex, 16))
			$officialRadicalVariants[$id][$form] = $true
		}
	}
}

try {
	Read-UnihanFile 'Unihan_IRGSources.txt' @('kRSUnicode', 'kTotalStrokes')
	Read-UnihanFile 'Unihan_Readings.txt' @('kJapaneseOn', 'kJapaneseKun')
	Read-UnihanFile 'Unihan_DictionaryLikeData.txt' @('kDefinition')
	Read-UnihanVariants
	Read-OfficialRadicalVariants
}
finally { $archive.Dispose() }

$data = [ordered]@{}
foreach ($character in ($records.Keys | Sort-Object)) {
	$record = $records[$character]
	if ($record.r -gt 0 -or $record.o -or $record.k -or $record.d) {
		$data[$character] = @($record.r, $record.o, $record.k, $record.d, $record.s)
	}
}

$json = ConvertTo-Json -InputObject $data -Depth 4 -Compress
$variantData = [ordered]@{}
foreach ($character in ($variantRecords.Keys | Sort-Object)) {
	$variantData[$character] = @($variantRecords[$character].Values)
}
$variantJson = ConvertTo-Json -InputObject $variantData -Depth 4 -Compress
$radicalVariantData = [ordered]@{}
foreach ($id in ($officialRadicalVariants.Keys | Sort-Object)) {
	$radicalVariantData[[string]$id] = @($officialRadicalVariants[$id].Keys | Sort-Object)
}
$radicalVariantJson = ConvertTo-Json -InputObject $radicalVariantData -Depth 4 -Compress
$header = "// Generated from Unicode 18.0.0 Unihan and CJKRadicals data; see raw/build-unihan.ps1.`r`nvar kanji_unihan = $json;`r`nvar radical_unicode_variants = $radicalVariantJson;`r`n"
$variantHeader = "// Generated from Unicode 18.0.0 Unihan variant data; see raw/build-unihan.ps1.`r`nvar kanji_unihan_variants = $variantJson;`r`n"
[System.IO.File]::WriteAllText($outputPath, $header, [System.Text.UTF8Encoding]::new($false))
[System.IO.File]::WriteAllText($variantOutputPath, $variantHeader, [System.Text.UTF8Encoding]::new($false))
Write-Output "Generated $($data.Count) Unicode records, $($variantRecords.Count) variant entries, and $($officialRadicalVariants.Count) official radical variant groups ($([math]::Round(([System.Text.Encoding]::UTF8.GetByteCount($header) / 1MB), 2)) MB core; $([math]::Round(([System.Text.Encoding]::UTF8.GetByteCount($variantHeader) / 1MB), 2)) MB deferred variants)."
