# Test in a separate PowerShell process. No network calls.
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$active='runner-201-r1'
. "$PSScriptRoot/Health.ps1"
$sha='12345678'*5
function Invoke-RestMethod {
 param($Uri,$Headers,$TimeoutSec)
 return 'version = "'+$remote+'"'
}
$remote='2.0.1'
if(RunnerUpdateAvailable $sha){throw 'Identical'}
$remote='2.0.2'
if(!(RunnerUpdateAvailable $sha)){throw 'Upgrade'}
$remote='1.0.1'
if(RunnerUpdateAvailable $sha){throw 'Downgrade'}
$active='github-test'
function git.exe {$global:LASTEXITCODE=0;return ('a'*40)}
function Invoke-RestMethod {return $diffFixture}
$diffFixture=@{status='ahead';files=@(@{filename='README.md'},@{filename='desktop/Worker.ps1'})}
if(RunnerUpdateAvailable $sha){throw 'Docs and launcher only'}
$diffFixture.files+=@{filename='apps/larp/src/main.rs'}
if(!(RunnerUpdateAvailable $sha)){throw 'Missing update'}
$diffFixture.files=@(@{filename='docs/example';previous_filename='crates/larp-gpu/src/example.rs'})
if(!(RunnerUpdateAvailable $sha)){throw 'Missed rename'}
$diffFixture.status='behind'
try{RunnerUpdateAvailable $sha;throw 'Accepted downgrade'}catch{if($_.Exception.Message -notmatch 'non avanza'){throw}}
'Runner comparison OK'
