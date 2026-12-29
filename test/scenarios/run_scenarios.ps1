# Runs the scenario tests: the whole game in a window (the GPU sim needs a renderer), driven
# by GUT. --fixed-fps 60 hands every frame exactly 1/60 s of game time however long it really
# took, so game time doesn't depend on the machine; --max-fps 120 runs it at up to 2x real time.
#
#   .\test\scenarios\run_scenarios.ps1                      # every scenario
#   .\test\scenarios\run_scenarios.ps1 -Select perf         # files with "perf" in the name
#   .\test\scenarios\run_scenarios.ps1 -Test frost          # tests with "frost" in the name
#   .\test\scenarios\run_scenarios.ps1 -Bench -Test 10k     # benches (bench_*.gd, minutes each), not tests
#
# Several can run at once in separate PowerShell processes, two at most: they share the GPU, so
# run files that judge speed (perf, horde_digger) on their own.
#
# Don't run it while a game started from the editor is open (MCP playtests): the test run takes
# the MCP runtime's port and rotates godot.log.
param(
	[string]$Select = "",
	[string]$Test = "",
	[switch]$Bench
)

$godot = "y:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe"
$project = Resolve-Path "$PSScriptRoot\..\.."
$gutArgs = @("-gconfig=", "-gdir=res://test/scenarios", "-gexit", "-glog=1", "-gcompact_mode")
if ($Select -ne "") { $gutArgs += "-gselect=$Select" }
if ($Test -ne "") { $gutArgs += "-gunit_test_name=$Test" }
if ($Bench) { $gutArgs += "-gprefix=bench_" }

# Godot here is a windowed program: PowerShell doesn't wait for it or see its output, so wait
# for it explicitly and print its log (the per-test results and GUT's summary) afterwards.
# One log per run, so groups of files (-Select) can run side by side.
$log = Join-Path $env:TEMP "pixel_td_scenarios_$PID.log"
$godotArgs = @("--path", "`"$project`"", "--fixed-fps", "60", "--max-fps", "120", "--disable-vsync",
	"--resolution", "1280x720", "--log-file", "`"$log`"", "-s", "addons/gut/gut_cmdln.gd") + $gutArgs
$run = Start-Process -FilePath $godot -ArgumentList $godotArgs -Wait -PassThru
$lines = Get-Content $log -Encoding UTF8
Remove-Item $log -ErrorAction SilentlyContinue
$start = [array]::IndexOf($lines, ($lines | Where-Object { $_ -like "GUT version*" } | Select-Object -First 1))
$lines[[math]::Max($start, 0)..($lines.Count - 1)] | Where-Object { $_.Trim() -ne "" }
exit $run.ExitCode
