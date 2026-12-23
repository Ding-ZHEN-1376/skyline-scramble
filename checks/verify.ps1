param([switch]$Export, [switch]$Render, [string]$Godot=$env:GODOT)
$ErrorActionPreference='Stop'
if (!$Godot) { $Godot=(Get-Command godot -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source }
$root=Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $root
if ($Render) { New-Item -ItemType Directory -Path 'shots' -Force | Out-Null }
function Invoke-SkylineCheck([string]$label,[string[]]$options) {
    $log=Join-Path $PSScriptRoot "$label.log"
    & $Godot --path game --log-file $log @options
    if($LASTEXITCODE -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|ERROR:|CHECK_FAILED')) {
        throw "$label failed. See $log"
    }
}
Invoke-SkylineCheck 'import' @('--headless','--editor','--import','--quit')
Invoke-SkylineCheck 'campus' @('--headless','-s','../checks/campus.gd')
Invoke-SkylineCheck 'balance' @('--headless','-s','../checks/balance.gd','--','--paths','--matches')
Invoke-SkylineCheck 'motion' @('--headless','-s','../checks/motion.gd')
Invoke-SkylineCheck 'rules' @('--headless','-s','../checks/rules.gd')
if ($Render) {
    Invoke-SkylineCheck 'screen' @('--audio-driver','Dummy','--resolution','1280x720','--fixed-fps','60','-s','../checks/screen.gd','--','--check')
}
if ($Export) {
    $models=@(Get-ChildItem -LiteralPath 'game/avatars' -File -Filter '*.glb')
    if ($models.Count -eq 10) {
        Invoke-SkylineCheck 'models' @('--headless','-s','../checks/pack_local.gd')
    } elseif ($models.Count -gt 0 -or (Test-Path -LiteralPath '本机角色.pck')) {
        throw 'Incomplete or stale local model set. Export a clean checkout or restore all ten local models.'
    }
    Invoke-SkylineCheck 'export' @('--headless','--export-release','Windows')
    $exe=Join-Path $root '天台乱斗.exe'
    $start=Get-Date
    $out=Join-Path $PSScriptRoot 'release.log'
    $opts=if($Render){'--resolution 1280x720 --fixed-fps 60'}else{'--headless'}
    $process=Start-Process -FilePath $exe -ArgumentList "$opts --log-file `"$out`" --audio-driver Dummy -- --audit" -Wait -PassThru -WindowStyle Hidden
    if(Select-String -LiteralPath $out -Pattern 'ERROR:|SCRIPT ERROR|WARNING:'){ throw "Release validation failed. See $out" }
    $log=Get-Item -LiteralPath 'checks/build-test.log'
    if($process.ExitCode -ne 0 -or $log.LastWriteTime -lt $start -or !(Select-String -LiteralPath $log.FullName -SimpleMatch 'AUDIT_PASS')){ throw 'Exported game audit failed' }
    $expected=if ($models.Count) { 'SKIN' } else { 'BOT' }
    if (@(Select-String -LiteralPath $log.FullName -Pattern " $expected$").Count -ne 10) { throw "Expected ten $expected visuals" }
    Get-Content $log.FullName
}
