param(
  [string]$DevEco = 'D:/CCKK/DevEco Studio'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$devEcoVariable = [Environment]::GetEnvironmentVariable('DevEco Studio')
if ($devEcoVariable -and -not $PSBoundParameters.ContainsKey('DevEco')) {
  $DevEco = Split-Path -Parent $devEcoVariable.TrimEnd(';', '\')
}
$tsc = Join-Path $DevEco 'tools/ohpm/node_modules/typescript/lib/tsc.js'
$node = (Get-Command node -ErrorAction SilentlyContinue).Source
if (-not $node) { $node = Join-Path $DevEco 'tools/node/node.exe' }
if (-not (Test-Path -LiteralPath $tsc)) { throw "未找到 DevEco 附带的 tsc：$tsc" }

$stage = Join-Path ([System.IO.Path]::GetTempPath()) ('zhishese-test-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $stage | Out-Null
try {
  $sources = Get-ChildItem -LiteralPath (Join-Path $root 'entry/src/main/ets/core') -Filter '*.ets'
  $inputs = foreach ($source in $sources) {
    $target = Join-Path $stage ($source.BaseName + '.ts')
    Copy-Item -LiteralPath $source.FullName -Destination $target
    $target
  }
  $outDir = Join-Path $stage 'compiled'
  & $node $tsc --target ES2020 --module commonjs --strict --skipLibCheck --outDir $outDir @inputs
  if ($LASTEXITCODE -ne 0) { throw '核心编译失败' }
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'core.test.cjs') -Destination $outDir
  & $node --test (Join-Path $outDir 'core.test.cjs')
  if ($LASTEXITCODE -ne 0) { throw '核心测试失败' }
} finally {
  $resolved = (Resolve-Path -LiteralPath $stage).Path
  $expectedParent = (Resolve-Path -LiteralPath ([System.IO.Path]::GetTempPath())).Path
  if ((Split-Path -Parent $resolved) -eq $expectedParent -and (Split-Path -Leaf $resolved) -like 'zhishese-test-*') {
    Remove-Item -LiteralPath $resolved -Recurse -Force
  }
}
