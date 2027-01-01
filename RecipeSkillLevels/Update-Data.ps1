# LibProfessionDB 최신판을 CurseForge에서 받아 Data.lua를 다시 만든다. 외부 도구가 필요 없다(Windows PowerShell 5.1).
# 실행: powershell -ExecutionPolicy Bypass -File Update-Data.ps1 [-Force]
#   -Force  이미 같은 버전이어도 다시 만든다.
param([switch]$Force)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem

$dataPath = Join-Path $PSScriptRoot 'Data.lua'
$workDir = Join-Path $PSScriptRoot '_work'
$utf8 = New-Object System.Text.UTF8Encoding $false

# 1. 현재 Data.lua의 버전과 값
$oldVersion = $null
$old = @{}
if (Test-Path $dataPath) {
    $oldText = [IO.File]::ReadAllText($dataPath, $utf8)
    $m = [regex]::Match($oldText, 'LibProfessionDB (\S+)')
    if ($m.Success) { $oldVersion = $m.Groups[1].Value }
    foreach ($m in [regex]::Matches($oldText, '(?m)^\[(\d+)\]=(\d+),')) {
        $old[[int]$m.Groups[1].Value] = [long]$m.Groups[2].Value
    }
}

# 2. Forever(1.60.1)용 최신 파일 찾기
$project = Invoke-RestMethod -Uri 'https://api.cfwidget.com/wow/addons/libprofessiondb' -UserAgent 'Mozilla/5.0'
$file = $project.files | Where-Object { $_.versions -contains '1.60.1' } |
    Sort-Object { [datetime]$_.uploaded_at } -Descending | Select-Object -First 1
if (-not $file) { throw 'Forever(1.60.1)용 LibProfessionDB 파일을 찾지 못했습니다.' }
$newVersion = [regex]::Match($file.name, 'ProfessionDB-v\d+(\.\d+)*').Value
Write-Host "현재: $oldVersion / 최신: $newVersion ($($file.uploaded_at))"
if ($newVersion -eq $oldVersion -and -not $Force) {
    Write-Host '이미 최신입니다. 다시 만들려면 -Force를 붙이세요.'
    return
}

# 3. 내려받기 (forgecdn 주소: 파일 ID 앞 4자리/나머지)
$id = [long]$file.id
$url = 'https://mediafilez.forgecdn.net/files/{0}/{1}/{2}' -f [math]::Floor($id / 1000), ($id % 1000), $file.name
New-Item -ItemType Directory -Force $workDir | Out-Null
$zipPath = Join-Path $workDir $file.name
if (-not (Test-Path $zipPath)) {
    Write-Host "내려받는 중: $url"
    Invoke-WebRequest -Uri $url -OutFile $zipPath -UserAgent 'Mozilla/5.0'
}

# 4. zip 안의 Forever 데이터 파일을 바로 읽어 숙련도 4단계만 뽑는다
$recipes = @{}      # spellID -> @(주황, 노랑, 초록, 회색, requiredSkill 또는 $null)
$borrowed = @{}     # requiredSkill을 Vanilla에서 빌린 spellID
$build = $null
$zip = [IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    $entries = $zip.Entries | Where-Object { $_.FullName -match '^ProfessionDB/Data/Forever/_core/[^/]+\.lua$' } |
        Sort-Object FullName
    if (-not $entries) { throw 'zip 안에 Data/Forever/_core 파일이 없습니다. LibProfessionDB 구조가 바뀌었는지 확인하세요.' }
    foreach ($entry in $entries) {
        $reader = New-Object IO.StreamReader($entry.Open(), $utf8)
        try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }

        $m = [regex]::Match($text, '-- build (\S+)')
        if ($m.Success) { $build = $m.Groups[1].Value }

        foreach ($m in [regex]::Matches($text, 'LoadBorrowed\("requiredSkill",\s*"[^"]*",\s*\{([^}]*)\}')) {
            foreach ($n in ($m.Groups[1].Value -split ',')) { if ($n.Trim()) { $borrowed[[int]$n.Trim()] = $true } }
        }

        # 레시피 항목은 탭 2개 들여쓰기의 [spellID] = { 로 시작한다
        $starts = [regex]::Matches($text, '(?m)^\t\t\[(\d+)\] = \{')
        for ($i = 0; $i -lt $starts.Count; $i++) {
            $begin = $starts[$i].Index
            $end = if ($i + 1 -lt $starts.Count) { $starts[$i + 1].Index } else { $text.Length }
            $chunk = $text.Substring($begin, $end - $begin)
            $d = [regex]::Match($chunk, '(?m)^\t\t\t\["difficulty"\] = \{\s*(\d+),\s*(\d+),\s*(\d+),\s*(\d+),')
            if (-not $d.Success) { continue }
            $r = [regex]::Match($chunk, '(?m)^\t\t\t\["requiredSkill"\] = (\d+),')
            $req = if ($r.Success) { [int]$r.Groups[1].Value } else { $null }
            $recipes[[int]$starts[$i].Groups[1].Value] = @(
                [int]$d.Groups[1].Value, [int]$d.Groups[2].Value, [int]$d.Groups[3].Value, [int]$d.Groups[4].Value, $req)
        }
    }
} finally { $zip.Dispose() }
if ($recipes.Count -lt 1000) { throw "레시피가 $($recipes.Count)개뿐입니다. 데이터 형식이 바뀌었는지 확인하세요." }

# 5. Data.lua 쓰기
$new = @{}
$unanchored = 0
$lines = New-Object System.Collections.Generic.List[string]
$lines.Add('-- 레시피 숙련도 4단계 (주황, 노랑, 초록, 회색). 자동 생성 파일이니 직접 고치지 않는다.')
$lines.Add("-- 출처: LibProfessionDB $newVersion (GPL v3), WoW Forever 빌드 $build 데이터")
$lines.Add('-- 값 = 주황 + 노랑*2^10 + 초록*2^20 + 회색*2^30, 주황 0은 알 수 없음')
$lines.Add('local _, ns = ...')
$lines.Add('ns.levels = {')
foreach ($sid in ($recipes.Keys | Sort-Object)) {
    $o, $y, $g, $t, $req = $recipes[$sid]
    # requiredSkill이 없거나 빌린 값이고 주황이 1이면 주황 값은 자리표시자다(LibProfessionDB README).
    if ($o -eq 1 -and ($null -eq $req -or $borrowed.ContainsKey($sid))) { $o = 0; $unanchored++ }
    foreach ($v in $o, $y, $g, $t) { if ($v -lt 0 -or $v -ge 1024) { throw "spell $sid 값 $v 이(가) 0~1023 범위를 벗어납니다." } }
    $packed = [long]$o + [long]$y * 1024 + [long]$g * 1048576 + [long]$t * 1073741824
    $new[$sid] = $packed
    $lines.Add("[$sid]=$packed,")
}
$lines.Add('}')
[IO.File]::WriteAllText($dataPath, ($lines -join "`n") + "`n", $utf8)

# 6. 바뀐 점 요약
$added = @($new.Keys | Where-Object { -not $old.ContainsKey($_) }).Count
$removed = @($old.Keys | Where-Object { -not $new.ContainsKey($_) }).Count
$changed = @($new.Keys | Where-Object { $old.ContainsKey($_) -and $old[$_] -ne $new[$_] }).Count
Write-Host ("완료: 레시피 {0}개 (주황 모름 {1}개), 빌드 {2}" -f $new.Count, $unanchored, $build)
Write-Host ("바뀐 점: 추가 {0}, 삭제 {1}, 값 변경 {2}" -f $added, $removed, $changed)
Write-Host '게임에서 /reload 하면 반영됩니다.'
