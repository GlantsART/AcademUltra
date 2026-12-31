# Бенчмарк игры: прогоняет сценарии perf_probe и дописывает результат в BENCHMARKS.md.
#
#   powershell -ExecutionPolicy Bypass -File tools\bench\bench.ps1            малый, около 2 минут
#   powershell -ExecutionPolicy Bypass -File tools\bench\bench.ps1 -Full      полный, около 12 минут
#
# -Note "текст"   пометка к записи          -NoSave   только показать, в файл не писать
# -Size 2560x1440 другое разрешение         -Force    мерить, даже если компьютер занят (попадёт в запись)
# -Godot путь     другой Godot              -Runner путь.ps1   запускать Godot через свою обёртку (очередь, скрытое окно)
param(
    [switch]$Full,
    [string]$Note = '',
    [string]$Size = '1920x1080',
    [string]$Godot = 'godot',
    [string]$Runner = '',
    [switch]$NoSave,
    [switch]$Force
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$repo = (Resolve-Path "$PSScriptRoot\..\..").Path
$file = Join-Path $repo 'BENCHMARKS.md'
$marker = '<!-- results: newest first -->'
$ru = [Globalization.CultureInfo]::GetCultureInfo('ru-RU')
$seconds = 16
$gpuLimit = 25   # %, чужая загрузка, при которой замер уже неверен; в покое бывает 5-10
$cpuLimit = 35   # % всего процессора; в покое бывает 10-20

# Первые три одинаковы в обоих наборах: малый можно сравнивать с полным.
$cases = @(
    @{ name = 'Прогулка по маршруту'; args = '--skipintro --case=walk' },
    @{ name = '20 бабок рядом, стрельба'; args = '--skipintro --case=fight' },
    @{ name = 'Поездка на машине'; args = '--skipintro --case=drive' }
)
if ($Full) {
    $cases += @(
        @{ name = 'Много крови и частиц'; args = '--skipintro --case=blood' },
        @{ name = 'Рейд у общежития'; args = '--mission=4 --fight --case=play' },
        @{ name = 'Бокс у Дома учёных'; args = '--mission=6 --fight --case=watch' },
        @{ name = 'Месть у горящей машины'; args = '--mission=rage --case=play' },
        @{ name = 'Площадь у «Ярче!»'; args = '--mission=yarche --case=play' }
    )
}
$repeats = if ($Full) { 3 } else { 1 }

function Get-Games { @(Get-Process -ErrorAction SilentlyContinue | Where-Object { ($_.Name -like 'Godot*' -or $_.Name -like 'AkademUltra*') -and $_.Name -notlike '*console*' }) }

# Чем занят компьютер без нас: '' или загрузка словами. Наименьшее из трёх измерений: короткий всплеск не в счёт.
function Get-Load {
    $gpu = @(); $cpu = @()
    foreach ($i in 1..3) {
        $engines = Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '*engtype_3D*' }
        $cards = $engines | Group-Object { $_.Name -replace '.*(luid_\w+?_\w+?)_phys.*', '$1' } | ForEach-Object { ($_.Group | Measure-Object UtilizationPercentage -Sum).Sum }
        $gpu += [double]($cards | Measure-Object -Maximum).Maximum
        $cpu += [double](Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction SilentlyContinue).PercentProcessorTime
        Start-Sleep -Milliseconds 300
    }
    $g = ($gpu | Measure-Object -Minimum).Minimum
    $c = ($cpu | Measure-Object -Minimum).Minimum
    if ($g -gt $gpuLimit -or $c -gt $cpuLimit) { "видеокарта $([math]::Round($g)) %, процессор $([math]::Round($c)) %" } else { '' }
}

function N($value, [int]$digits = 0) { ([double]$value).ToString("N$digits", $ru) }

# Один запуск игры. Возвращает разобранную строку PERF_JSON или $null. -Import: импорт ресурсов, $true или $null.
function Invoke-Game([string]$arguments, [int]$limit, [switch]$Import) {
    $out = Join-Path $env:TEMP "academ_bench_$PID.txt"
    $exe = $Godot
    if ($Runner) { $exe = 'powershell.exe'; $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$Runner`" $arguments"; $limit += 2400 }
    $p = Start-Process $exe $arguments -WorkingDirectory $repo -PassThru -NoNewWindow -RedirectStandardOutput $out -RedirectStandardError "$out.err"
    $null = $p.Handle   # без этого ExitCode пустой
    if (-not $p.WaitForExit($limit * 1000)) {
        & taskkill /PID $p.Id /T /F | Out-Null
        Write-Host "    зависло, остановлено через $limit с" -ForegroundColor Red
        return $null
    }
    $text = @(Get-Content $out, "$out.err" -Encoding UTF8 -ErrorAction SilentlyContinue)
    Remove-Item $out, "$out.err" -ErrorAction SilentlyContinue
    $bad = @($text | Select-String 'SCRIPT ERROR|Parse Error|^Окно |^Замер не')
    $line = $text | Where-Object { $_ -like 'PERF_JSON *' } | Select-Object -Last 1
    if ($p.ExitCode -ne 0 -or $bad.Count -or (-not $line -and -not $Import)) {
        Write-Host "    ошибка, код $($p.ExitCode)" -ForegroundColor Red
        $bad | Select-Object -First 3 | ForEach-Object { Write-Host "    $($_.Line)" }
        return $null
    }
    if ($Import) { return $true }
    $line.Substring(10) | ConvertFrom-Json
}

# Характеристики компьютера. Имя компьютера и пользователя в файл не попадают.
function Get-Computer([string]$adapter) {
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $video = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -eq $adapter } | Select-Object -First 1
    $gpu = $adapter
    if ($video) {
        # AdapterRAM не умеет больше 4 ГБ, настоящий объём лежит в реестре
        $class = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
        $vram = Get-ChildItem $class -ErrorAction SilentlyContinue | ForEach-Object { Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue } |
            Where-Object { $_.DriverDesc -eq $adapter -and $_.'HardwareInformation.qwMemorySize' } | Select-Object -First 1
        if ($vram) { $gpu += ", $([math]::Round($vram.'HardwareInformation.qwMemorySize' / 1GB)) ГБ" }
        $driver = $video.DriverVersion
        if ($adapter -like 'NVIDIA*') { $d = $driver -replace '\D', ''; $driver = $d.Substring($d.Length - 5, 3) + '.' + $d.Substring($d.Length - 2) }
        $gpu += ", драйвер $driver"
    }
    $modules = @(Get-CimInstance Win32_PhysicalMemory)
    $types = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5' }
    $ram = "$([math]::Round(($modules | Measure-Object Capacity -Sum).Sum / 1GB)) ГБ $($types[[int]$modules[0].SMBIOSMemoryType]), $($modules[0].ConfiguredClockSpeed) МТ/с, модулей: $($modules.Count)"
    $disk = 'не определён'
    try {
        $number = (Get-Partition -DriveLetter $repo.Substring(0, 1)).DiskNumber
        $d = Get-PhysicalDisk | Where-Object { $_.DeviceId -eq "$number" }
        $kind = if ("$($d.MediaType)" -eq 'Unspecified') { 'тип не определён' } else { "$($d.MediaType)" }
        $disk = "$kind $($d.BusType), $($d.FriendlyName.Trim()), $([math]::Round($d.Size / 1GB)) ГБ"
    } catch { }
    $os = Get-CimInstance Win32_OperatingSystem
    $battery = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
    $power = if (-not $battery) { '' } elseif ($battery.BatteryStatus -eq 1) { ', **от батареи**' } else { ', питание от сети' }
    [ordered]@{
        'Процессор' = "$($cpu.Name.Trim()), ядер: $($cpu.NumberOfCores), потоков: $($cpu.NumberOfLogicalProcessors)"
        'Видеокарта' = $gpu
        'Оперативная память' = $ram
        'Диск с игрой' = $disk
        'Система' = "$($os.Caption -replace '^(Microsoft|Майкрософт)\s+', '') (сборка $($os.BuildNumber))$power"
    }
}

if (-not $NoSave -and -not ((Test-Path $file) -and [IO.File]::ReadAllText($file).Contains($marker))) {
    Write-Host "Некуда записать результат: нет BENCHMARKS.md или строки $marker в нём. Верните файл из git или добавьте -NoSave." -ForegroundColor Red
    exit 1
}
if (-not $Runner -and (Get-Games).Count -and -not $Force) {
    Write-Host 'Уже запущен Godot или игра: замер будет неверным. Закройте их или добавьте -Force.' -ForegroundColor Yellow
    exit 2
}

$load0 = Get-Load
if ($load0) {
    Write-Host "Компьютер занят другим: $load0. Числа будут занижены." -ForegroundColor Yellow
    if (-not $Force) { Write-Host 'Закройте игры и тяжёлые программы или добавьте -Force.' -ForegroundColor Yellow; exit 2 }
}

# Состояние репозитория на начало замера
$branch = git -C $repo rev-parse --abbrev-ref HEAD
$commit = git -C $repo rev-parse --short HEAD
$subject = git -C $repo log -1 --format=%s
$ErrorActionPreference = 'Continue'   # git пишет предупреждения о концах строк в stderr
$dirty = @(git -C $repo status --porcelain 2>$null | Where-Object { $_ -notmatch '\.import"?$|BENCHMARKS\.md$' }).Count
$ErrorActionPreference = 'Stop'
$when = Get-Date

# Своя папка данных: настройки по умолчанию, сохранения игрока не тронуты. Кэш шейдеров в ней остаётся между замерами.
$appdata = $env:APPDATA
$env:APPDATA = Join-Path $env:TEMP 'academ_bench'
New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
Get-ChildItem $env:APPDATA -Recurse -Include preferences.cfg, route.json -ErrorAction SilentlyContinue | Remove-Item
$busy = @(if ($load0) { $load0 })
$results = @()
$loads = @()
$first = $null
try {
    if (-not (Test-Path "$repo\game\.godot\imported")) {
        Write-Host 'Первый импорт ресурсов...'
        # Godot иногда падает уже на выходе, когда всё импортировано: второй раз проходит
        if (-not (Invoke-Game '--headless --path game --import' 900 -Import) -and -not (Invoke-Game '--headless --path game --import' 900 -Import)) {
            Write-Host 'Импорт не удался, замера не будет.' -ForegroundColor Red
            exit 1
        }
    }
    Write-Host 'Прогрев...'
    $null = Invoke-Game "--path game res://tests/perf_probe.tscn -- --skipintro --god --case=walk --seconds=4 --warmup=1 --size=$Size" 240
    $step = 0
    foreach ($case in $cases) {
        $runs = @()
        foreach ($k in 1..$repeats) {
            $step++
            Write-Host "[$step/$($cases.Count * $repeats)] $($case.name)"
            $r = Invoke-Game "--path game res://tests/perf_probe.tscn -- $($case.args) --god --seconds=$seconds --size=$Size" 240
            if ((Get-Games).Count) { $busy += 'другой Godot или игра' }
            $now = Get-Load
            if ($now) { $busy += $now; Write-Host "    компьютер занят: $now" -ForegroundColor Yellow }
            if ($r) {
                Write-Host "    $(N $r.fps) FPS"
                $runs += $r
                $loads += $r.load
                if (-not $first) { $first = $r }
            }
        }
        # из нескольких прогонов берётся средний по FPS, целиком
        $middle = if ($runs.Count) { @($runs | Sort-Object { $_.fps })[[int][math]::Floor(($runs.Count - 1) / 2)] } else { $null }
        $results += @{ name = $case.name; run = $middle; ok = $runs.Count }
    }
} finally {
    $env:APPDATA = $appdata
}
if (-not $first) { Write-Host 'Ни один сценарий не прошёл, записывать нечего.' -ForegroundColor Red; exit 1 }

$kind = if ($Full) { 'полный' } else { 'малый' }
$text = @("## $($when.ToString('dd.MM.yyyy HH:mm')), $kind, ``$branch`` ``$commit``", '', "Коммит: $subject$(if ($dirty) { ". **Есть незакоммиченные правки: $dirty**" })", '')
if ($Note) { $text += @("Пометка: $Note", '') }
$text += @('| Компьютер | |', '|---|---|')
$pc = Get-Computer $first.gpu
foreach ($key in $pc.Keys) { $text += "| $key | $($pc[$key]) |" }
$text += "| Условия | $($first.size -replace 'x', '×'), Godot $($first.engine), $($first.driver), прогонов: $repeats |"
$text += @('', '| Сценарий | FPS | FPS в худшем 1 % | Кадр, мс | 99 % кадров, мс | Худший, мс | Процессор, мс | Видеокарта, мс | Тик физики, мс | Рывков |', '|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|')
foreach ($r in $results) {
    $x = $r.run
    if (-not $x) { $text += "| $($r.name) | не прошёл | | | | | | | | |"; continue }
    $name = if ($r.ok -lt $repeats) { "$($r.name) (прогонов: $($r.ok))" } else { $r.name }
    $text += "| $name | **$(N $x.fps)** | $(N (1000 / $x.p99)) | $(N $x.p50 2) | $(N $x.p99 2) | $(N $x.max 1) | $(N $x.cpu 2) | $(N $x.gpu_ms 2) | $(N $x.tick 2) | $($x.spikes) |"
}
$ok = @($results | Where-Object { $_.run } | ForEach-Object { $_.run })
$load = ($loads | Sort-Object)[[int][math]::Floor(($loads.Count - 1) / 2)]
$text += @('', "Загрузка уровня: $(N ($load / 1000) 1) с. Видеопамять: до $(N (($ok | Measure-Object vram -Maximum).Maximum)) МБ.")
if ($busy.Count) { $text += @('', "**Компьютер был занят другим ($($busy[0])). Числа занижены, для сравнения не годятся.**") }
$text += ''

Write-Host ''
$text | ForEach-Object { Write-Host $_ }
if (-not $NoSave) {
    $old = [IO.File]::ReadAllText($file).Replace("`r`n", "`n")
    if (-not $old.Contains($marker)) { throw "В BENCHMARKS.md нет строки $marker" }
    $new = $old.Replace($marker, "$marker`n`n" + ($text -join "`n").TrimEnd())
    [IO.File]::WriteAllText($file, $new, (New-Object Text.UTF8Encoding $false))
    Write-Host 'Записано в BENCHMARKS.md. Закоммитьте файл, чтобы результат остался в репозитории.'
}
if (@($results | Where-Object { -not $_.run }).Count) { exit 1 }
exit 0
