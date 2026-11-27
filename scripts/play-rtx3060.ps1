# ============================================================================
# VIctory-Belobug-NVIDIA -- Perfil RTX 3060 12 GB + i5-14600KF
# Cache e Dados em F:\jogo\victory_cache e F:\jogo\victory_data
# ============================================================================
#
# Uso:
#   .\scripts\play-rtx3060.ps1                  -> Perfil completo 1080p + patches
#   .\scripts\play-rtx3060.ps1 -Safe            -> Modo seguro (sem patches experimentais)
#   .\scripts\play-rtx3060.ps1 -Warm            -> Pre-aquece shaders antes de abrir
#   .\scripts\play-rtx3060.ps1 -Upscaler dlss   -> Ativa DLSS via OptiScaler
#   .\scripts\play-rtx3060.ps1 -SeriesS         -> Forca perfil Series S (Lockhart)
#   .\scripts\play-rtx3060.ps1 -RayTracing      -> Ativa ray-tracing (mais pesado)
# ============================================================================

param(
  [string]$Exe        = 'F:\jogo\grand theft auto 6\Games\GTA 6\game_scarlett_master.exe',
  [switch]$Warm,
  [switch]$Safe,
  [switch]$SeriesS,
  [switch]$RayTracing,
  [ValidateSet('quality', 'balanced', 'performance')][string]$Fsr4K,
  [ValidateSet('diag', 'release')][string]$Build = 'diag',
  [string]$OptiScaler = '',
  [string]$Upscaler   = 'xess',
  [switch]$FrameGen,
  [hashtable]$More    = @{}
)

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not (Test-Path -LiteralPath $Exe)) { Write-Host "Executavel do jogo nao encontrado: $Exe"; exit 1 }

# Diretorios de cache e dados em F: (nao usa C:)
$cacheDir = 'F:\jogo\victory_cache'
$dataDir  = 'F:\jogo\victory_data'
New-Item -ItemType Directory -Force $cacheDir | Out-Null
New-Item -ItemType Directory -Force $dataDir  | Out-Null

# Auto-detectar OptiScaler na raiz do fork
if (-not $OptiScaler) {
  $near = Join-Path $repoRoot 'OptiScaler'
  if (Test-Path (Join-Path $near 'OptiScaler.dll')) { $OptiScaler = $near }
}

$victory = Join-Path $repoRoot "target\$Build\victory.exe"
if (-not (Test-Path -LiteralPath $victory)) {
  Write-Host "[Belobug] victory.exe nao encontrado em $victory. Compile primeiro com:" -ForegroundColor Red
  Write-Host "  cargo build --locked --profile diag -p victory --features diagnostics" -ForegroundColor Yellow
  exit 1
}

# Configuracoes base do fork VIctory-Belobug-NVIDIA + RTX 3060 12 GB
$settings = [ordered]@{
  # ---- Cache e dados em F: -------------------------------------------------
  VICTORY_CACHE_DIR         = $cacheDir
  VICTORY_DATA_DIR          = $dataDir
  VICTORY_GAME_DIR          = Split-Path -Parent (Resolve-Path -LiteralPath $Exe).Path
  VICTORY_FIDELITYFX_DIR    = $repoRoot

  # ---- Resolucao / FPS / Controles GTA V PC --------------------------------
  VICTORY_OUTPUT            = '1920x1080'
  VICTORY_FRAME_INTERVAL_MS = '16.667'
  VICTORY_KBM_GTA           = '1'

  # ---- Pipeline / Watchdog fix (evita crash 0x23cf683 em cutscenes) --------
  VICTORY_POKE              = '71B6331:1'
  VICTORY_PIPELINE_WAIT_MS  = '500'
  VICTORY_SCREEN_WAIT_MS    = '3000'

  # ---- Config base Belobug -------------------------------------------------
  VICTORY_TEXTURE_NO_WAIT   = '1'
  VICTORY_RELAY             = '2'
  VICTORY_WIDE_BACK         = '1'
  VICTORY_CARD_REHASH_RUNS  = '1'
  VICTORY_JOIN_COPIES       = '1'
  VICTORY_INDIRECT_WINDOW   = '1'
  VICTORY_RELAY_COPY        = '1'
  VICTORY_CARD_STEPS        = '2'
  VICTORY_INDIRECT_BATCH    = '2'
  VICTORY_MAP_THREADS       = '1'
  VICTORY_TITLE_PRIORITIES  = '0'
  VICTORY_CARD_AWAKE        = '1'
  VICTORY_SHOW_AFTER        = '1'
  VICTORY_AMBIENT           = '0.8'

  # ---- Gestao de VRAM para RTX 3060 12 GB ----------------------------------
  VICTORY_TEXTURE_BUDGET_MB = '6144'
  VICTORY_VRAM_EVICT        = '82'
  VICTORY_LEVELS_ON_DEMAND  = '1'

  # ---- RAGE C++ Shim (winmm.dll sem deadlock de PSO) -----------------------
  SHIM_FPS_TARGET           = '30'
  SHIM_SHADER_BUDGET_MS     = '40'
  SHIM_HOT_THREADS          = '4'
  SHIM_WARM_THREADS         = '6'
  SHIM_DRAW_TIMEOUT_MS      = '8000'
  SHIM_VRAM_THROTTLE_PCT    = '82'
}

if ($Build -eq 'diag') { $settings['VICTORY_D3D12_DRED'] = 'light' }

if ($Safe) {
  $settings['VICTORY_UNDER_WIDE'] = '0'
  $settings['VICTORY_LAND_ECHO']  = '0'
  $settings['VICTORY_RELAY']      = '1'
  Write-Host '[Belobug] Modo SAFE ativo' -ForegroundColor Yellow
} else {
  $settings['VICTORY_THIN']            = '1'
  $settings['VICTORY_JOIN_PARTS']      = '8'
  $settings['VICTORY_UPLOAD_AHEAD']    = '1'
  # Renderer patches do fork Belobug (mais FPS, menos CPU overhead)
  $settings['VICTORY_PORT_CONSTANTS']   = '1'
  $settings['VICTORY_PORT_DESCRIPTORS'] = '1'
  $settings['VICTORY_PORT_CBV']         = '1'
  $settings['VICTORY_PORT_GUARD']       = '1'
  $settings['VICTORY_PORT_JOURNAL']     = '1'
}

if ($RayTracing) { $settings['VICTORY_BVH_BUILDER'] = '1' }
if ($Fsr4K)      { $settings['VICTORY_FSR_4K'] = $Fsr4K.ToLowerInvariant() }

$console = @()
if ($SeriesS) {
  $console = @('--console', 'series-s')
  Write-Host '[Belobug] Console: Xbox Series S (Lockhart)' -ForegroundColor Cyan
} else {
  Write-Host '[Belobug] Console: Xbox Series X (1080p via VICTORY_OUTPUT)' -ForegroundColor Cyan
}

# OptiScaler (DLSS / FrameGen)
function Set-IniValue([string]$Text, [string]$Section, [string]$Key, [string]$Value) {
  $lines = $Text -split "`r?`n"
  $in = $false; $done = $false
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^\[(.+)\]\s*$') { $in = ($Matches[1] -eq $Section); continue }
    if ($in -and -not $done -and $lines[$i] -match ('^' + [regex]::Escape($Key) + '\s*=')) {
      $lines[$i] = "$Key=$Value"; $done = $true
    }
  }
  $lines -join "`r`n"
}

function Initialize-Opti([string]$VictoryExe, [string]$OptiDir, [string]$UpscalerName, [bool]$UseFrameGen) {
  $exeDir = Split-Path $VictoryExe -Parent
  $to     = Join-Path $exeDir 'opti'
  New-Item -ItemType Directory -Force $to | Out-Null
  $stamp = Join-Path $to 'optiscaler.from'
  $from  = (Get-Item (Join-Path $OptiDir 'OptiScaler.dll')).LastWriteTimeUtc.Ticks.ToString() + ' ' + $OptiDir
  if (-not (Test-Path $stamp) -or (Get-Content $stamp -Raw).Trim() -ne $from) {
    Get-ChildItem $OptiDir -File | Where-Object { $_.Extension -in '.dll', '.ini' } | Copy-Item -Destination $to -Force
    Get-ChildItem $OptiDir -Directory | Where-Object { $_.Name -ne 'Licenses' } | Copy-Item -Destination $to -Recurse -Force
    Copy-Item (Join-Path $OptiDir 'OptiScaler.dll') (Join-Path $to 'dxgi.dll') -Force
    Remove-Item (Join-Path $to 'OptiScaler.dll') -Force -ErrorAction SilentlyContinue
    Set-Content $stamp $from
  }
  $ini = Get-Content (Join-Path $OptiDir 'OptiScaler.ini') -Raw
  $ini = Set-IniValue $ini 'Upscalers' 'Dx12Upscaler' $UpscalerName
  $ini = Set-IniValue $ini 'FrameGen'  'Enabled'      ($(if ($UseFrameGen) { 'true' } else { 'false' }))
  Set-Content (Join-Path $to 'OptiScaler.ini') $ini -NoNewline

  $copy = Join-Path $to (Split-Path $VictoryExe -Leaf)
  if (-not (Test-Path $copy) -or
      (Get-Item $copy).LastWriteTimeUtc -ne (Get-Item $VictoryExe).LastWriteTimeUtc -or
      (Get-Item $copy).Length           -ne (Get-Item $VictoryExe).Length) {
    Copy-Item $VictoryExe $copy -Force
  }
  foreach ($extra in @('winmm.dll', 'nvngx_dlss.dll', 'amd_fidelityfx_upscaler_dx12.dll')) {
    $srcExtra = Join-Path $repoRoot $extra
    $dstExtra = Join-Path $to       $extra
    if ((Test-Path $srcExtra) -and
        (-not (Test-Path $dstExtra) -or
         (Get-Item $srcExtra).LastWriteTimeUtc -ne (Get-Item $dstExtra).LastWriteTimeUtc)) {
      Copy-Item $srcExtra $dstExtra -Force
    }
  }
  return $copy
}

$useOpti = $OptiScaler -and ($FrameGen -or $Upscaler -eq 'dlss')
if ($useOpti) {
  $victory = Initialize-Opti $victory (Resolve-Path $OptiScaler).Path $Upscaler ([bool]$FrameGen)
  if (-not $Fsr4K) { $settings['VICTORY_FSR_4K'] = 'quality' }
  Write-Host "[Belobug] OptiScaler ativo: Upscaler=$Upscaler | FrameGen=$([bool]$FrameGen)" -ForegroundColor Green
}

foreach ($k in $More.Keys) { $settings[$k] = $More[$k] }

# Limpa variaveis VICTORY_* herdadas que nao sejam de caminhos
$keepPaths = 'VICTORY_CONFIG', 'VICTORY_GAME_DIR', 'VICTORY_CACHE_DIR', 'VICTORY_DATA_DIR', 'VICTORY_FIDELITYFX_DIR'
Get-ChildItem Env:VICTORY_* | Where-Object { $_.Name -notin $keepPaths } | ForEach-Object {
  Remove-Item "Env:$($_.Name)"
}
foreach ($k in $settings.Keys) { Set-Item -Path "Env:$k" -Value $settings[$k] }

if (Get-Process -Name victory -ErrorAction SilentlyContinue) {
  Write-Host 'O jogo ja esta em execucao.' -ForegroundColor Red
  exit 1
}

Push-Location $repoRoot
try {
  if ($Warm) {
    Write-Host '[Belobug] Pre-aquecendo shaders (--warm all)...' -ForegroundColor Yellow
    & $victory translate $Exe --warm all
    & $victory warm $Exe
  }
  Write-Host '[Belobug] Iniciando GTA VI...' -ForegroundColor Green
  & $victory run $Exe --execute @console
} finally {
  Pop-Location
}
