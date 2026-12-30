# Test in a separate PowerShell process. No network calls.
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$active='runner-120-r1'
. "$PSScriptRoot/Health.ps1"
$sha='12345678'*5
function Invoke-RestMethod {
 param($Uri,$Headers,$TimeoutSec)
 $expected="https://api.github.com/repos/sangue517/UPicatura-RePs/compare/${includedCommit}...$sha"
 if($Uri -cne $expected){throw "Unexpected URL - $Uri"}
 return $diffFixture
}
if(RunnerUpdateAvailable $includedCommit){throw 'Identical release'}
$diffFixture=@{status='ahead';files=@(@{filename='README.md'},@{filename='desktop/Worker.ps1'})}
if(RunnerUpdateAvailable $sha){throw 'Docs and launcher only'}
$diffFixture.files+=@{filename='apps/larp/src/main.rs'}
if(!(RunnerUpdateAvailable $sha)){throw 'Missing update'}
$diffFixture.files=@(@{filename='docs/example';previous_filename='crates/larp-gpu/src/example.rs'})
if(!(RunnerUpdateAvailable $sha)){throw 'Missed rename'}
$diffFixture.status='behind'
try{RunnerUpdateAvailable $sha;throw 'Accepted downgrade'}catch{if($_.Exception.Message -notmatch 'non avanza'){throw}}
'Runner comparison OK'
