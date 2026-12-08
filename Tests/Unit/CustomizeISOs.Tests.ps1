# Parameters
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '', Justification = 'The mocks run inside the script under test, where $script: is that script''s scope; the globals hold the fake log and exit code and are removed in AfterAll.')]
Param ()

BeforeAll {
    # Refuse to run elevated, so a mock that failed to load can never mount or build an ISO
    If ((New-Object -TypeName Security.Principal.WindowsPrincipal -ArgumentList ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -eq $true) {
        throw "Run the unit tests in a session that isn't elevated."
    }
    # Parse the script and write a copy without its #Requires lines, so it runs unelevated and without the OZO modules
    $script:ScriptPath = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..\..\ozo-ad-lab-customize-isos.ps1")).ProviderPath
    $script:ParseErrors = $null
    $script:Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$script:ParseErrors)
    $script:Text = Get-Content -LiteralPath $script:ScriptPath -Raw
    $Folder = Join-Path -Path $TestDrive -ChildPath "ScriptUnderTest"
    $null = New-Item -ItemType Directory -Path $Folder -Force
    $script:ScriptUnderTest = Join-Path -Path $Folder -ChildPath "ozo-ad-lab-customize-isos.ps1"
    Set-Content -LiteralPath $script:ScriptUnderTest -Value ($script:Text -replace '(?m)^#Requires .*\r?$', '') -Encoding Ascii
    # Define stubs for commands that aren't installed, so they can be mocked
    $global:OZOTestStubNames = [System.Collections.Generic.List[String]]::new()
    ForEach ($Name in @("New-OZOLogger", "Mount-DiskImage", "Get-DiskImage", "Get-Volume", "Dismount-DiskImage", "Export-WindowsImage")) {
        # Determine if the command is unavailable
        If ($null -eq (Get-Command -Name $Name -ErrorAction SilentlyContinue)) {
            $null = New-Item -Path ("Function:\global:" + $Name) -Value ([ScriptBlock]::Create('[CmdletBinding()] Param ($ImagePath, $SourceImagePath, $SourceIndex, $DestinationImagePath, [Switch]$NoDriveLetter, [Parameter(ValueFromPipeline = $true)]$DiskImage) Process { throw "Stub" }')) -Force
            $global:OZOTestStubNames.Add($Name)
        }
    }
    # Make every command that changes the host fail closed unless a test mocks it
    ForEach ($Name in @("Mount-DiskImage", "Dismount-DiskImage", "Export-WindowsImage", "Start-Process", "Move-Item", "Copy-Item", "Unblock-File")) {
        Mock -CommandName $Name -MockWith { throw "Unmocked command; the unit tests must never change the host." }
    }
    # Save the environment variables that the tests point at the TestDrive
    $script:RealEnvironment = @{ USERPROFILE = $Env:USERPROFILE; SystemDrive = $Env:SystemDrive; ProgramFilesX86 = ${Env:ProgramFiles(x86)} }
    # New-TestHost function; creates a fake system drive, user profile, ADK and lab folder under the TestDrive and points the environment at them
    Function New-TestHost {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test helper; it writes under the Pester TestDrive and changes process environment variables that AfterEach restores.')]
        [CmdletBinding()]
        Param ([String]$LabFolder = "ozo-lab", [Boolean]$WithOscdimg = $true, [String]$RootSuffix = "")
        # Use a root with a space, so the oscdimg quoting is exercised; append RootSuffix, such as " [1]", to exercise wildcard characters
        $Root = Join-Path -Path $TestDrive -ChildPath ("host " + [Guid]::NewGuid().Guid.Substring(0, 8) + $RootSuffix)
        $Env:SystemDrive = $Root
        $Env:USERPROFILE = Join-Path -Path $Root -ChildPath "Users\tester"
        ${Env:ProgramFiles(x86)} = Join-Path -Path $Root -ChildPath "Program Files (x86)"
        $null = New-Item -ItemType Directory -Path (Join-Path -Path $Env:USERPROFILE -ChildPath "Downloads") -Force
        # Determine if oscdimg should exist
        If ($WithOscdimg -eq $true) {
            $null = New-Item -ItemType File -Path (Join-Path -Path ${Env:ProgramFiles(x86)} -ChildPath "Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe") -Force
        }
        # Determine if a lab folder should exist
        If ([String]::IsNullOrEmpty($LabFolder) -eq $false) {
            $Lab = Join-Path -Path $Root -ChildPath $LabFolder
            ForEach ($Item in @("Builds\Client", "Builds\Server", "WIM\Windows Client", "WIM\Windows Server", "Mount", "ISO")) { $null = New-Item -ItemType Directory -Path (Join-Path -Path $Lab -ChildPath $Item) -Force }
            $null = New-Item -ItemType File -Path (Join-Path -Path $Lab -ChildPath "ISO\microsoft-windows-client-evaluation.iso"), (Join-Path -Path $Lab -ChildPath "ISO\microsoft-windows-server-evaluation.iso") -Force
        }
        return $Root
    }
    # Get-LogText function; returns every logged message as one string
    Function Get-LogText {
        ($global:OZOTestLog | ForEach-Object { $_.Message }) -join "`n"
    }
}

AfterAll {
    # Restore the environment and remove the stubs and globals
    $Env:USERPROFILE = $script:RealEnvironment.USERPROFILE
    $Env:SystemDrive = $script:RealEnvironment.SystemDrive
    ${Env:ProgramFiles(x86)} = $script:RealEnvironment.ProgramFilesX86
    ForEach ($Name in $global:OZOTestStubNames) { Remove-Item -Path ("Function:\global:" + $Name) -ErrorAction SilentlyContinue }
    Remove-Variable -Name OZOTestStubNames, OZOTestLog, OZOTestExitCode, OZOTestAttached, OZOTestMountVol, OZOTestMountAcl -Scope Global -ErrorAction SilentlyContinue
}

Describe "Script file" {
    It "parses without errors" {
        $script:ParseErrors | Should -BeNullOrEmpty
    }
    It "has version 1.1.0, its existing GUID, the One Zero One author address and the GPL-2.0-only copyright line" {
        $script:Text | Should -Match '\.VERSION 1\.1\.0'
        $script:Text | Should -Match '\.AUTHOR Andy Lievertz <alievertz@onezeroone\.dev>'
        $script:Text | Should -Match '\.GUID 107291d5-0444-4f57-b173-8578b222576b'
        $script:Text | Should -Match ([Regex]::Escape('.COPYRIGHT Copyright (C) 2025-2026 Andy Lievertz. Released under the GNU General Public License, version 2 only (GPL-2.0-only).'))
    }
    It "requires elevation, Windows PowerShell 5.1 and OZOLogger 1.1.0, but not the OZO module, which it never calls" {
        $Requirements = $script:Ast.ScriptRequirements
        $Requirements.IsElevationRequired | Should -BeTrue
        $Requirements.RequiredPSVersion | Should -Be ([Version]"5.1")
        @($Requirements.RequiredModules | ForEach-Object { $_.Name + " " + $_.Version }) | Should -Be @("OZOLogger 1.1.0")
    }
    It "has no trailing whitespace" {
        @(Get-Content -LiteralPath $script:ScriptPath | Where-Object { $_ -match '[ \t]+$' }).Count | Should -Be 0
    }
    It "keeps the -OZOADLabDir parameter, adds the alias -OZOLabDir and defaults to ozo-lab" {
        $Parameter = $script:Ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq "OZOADLabDir" }
        $Parameter.DefaultValue.Extent.Text | Should -Be '(Join-Path -Path $Env:SystemDrive -ChildPath "ozo-lab")'
        (Get-Command -Name $script:ScriptUnderTest).Parameters["OZOADLabDir"].Aliases | Should -Contain "OZOLabDir"
    }
}

Describe "ozo-ad-lab-customize-isos" {
    BeforeEach {
        # Reset the log and the oscdimg exit code, and mock every command the script calls
        $global:OZOTestLog = [System.Collections.Generic.List[PSCustomObject]]::new()
        $global:OZOTestExitCode = 0
        Mock -CommandName New-OZOLogger -MockWith {
            $Logger = [PSCustomObject]@{}
            $Logger | Add-Member -MemberType ScriptMethod -Name Write -Value { Param ([String]$Message, [String]$Level) $global:OZOTestLog.Add([PSCustomObject]@{ Level = $Level; Message = $Message }) }
            $Logger
        }
        # Track which images are attached, so Get-DiskImage reports what Mount-DiskImage and Dismount-DiskImage did
        $global:OZOTestAttached = @{}
        Mock -CommandName Mount-DiskImage -MockWith { $global:OZOTestAttached[[String]$ImagePath] = $true }
        # Return a client-only CIM instance, so it binds to Get-Volume's typed pipeline parameter as the real object does
        Mock -CommandName Get-DiskImage -MockWith { New-CimInstance -ClassName MSFT_DiskImage -Namespace root/Microsoft/Windows/Storage -ClientOnly -Property @{ ImagePath = [String]$ImagePath; Attached = ($global:OZOTestAttached[[String]$ImagePath] -eq $true) } }
        # Return a volume without a drive letter, named by its volume GUID path, as an ISO mounted with -NoDriveLetter is
        Mock -CommandName Get-Volume -MockWith { [PSCustomObject]@{ DriveLetter = $null; Path = '\\?\Volume{00000000-0000-0000-0000-000000000001}\' } }
        Mock -CommandName Copy-Item -MockWith { }
        Mock -CommandName Dismount-DiskImage -MockWith { $global:OZOTestAttached[[String]$ImagePath] = $false }
        Mock -CommandName Move-Item -MockWith { }
        Mock -CommandName Export-WindowsImage -MockWith { }
        Mock -CommandName Unblock-File -MockWith { }
        Mock -CommandName Start-Process -MockWith { [PSCustomObject]@{ ExitCode = $global:OZOTestExitCode } }
        # Fake mountvol: attaching puts a file in the mount point folder, as the volume's contents appear there; /D removes the mount point and leaves an empty ordinary folder; each call and the folder's permissions are recorded
        $global:OZOTestMountVol = [System.Collections.Generic.List[String]]::new()
        $global:OZOTestMountAcl = [System.Collections.Generic.List[Object]]::new()
        Mock -CommandName Start-Process -ParameterFilter { $FilePath -like "*\mountvol.exe" } -MockWith {
            $global:OZOTestMountVol.Add("$ArgumentList")
            If ("$ArgumentList" -match '^"(.+)" (\S+)$') {
                $Folder = $Matches[1]
                If ($Matches[2] -eq "/D") {
                    If (([System.IO.File]::GetAttributes($Folder) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                        [System.IO.Directory]::Delete($Folder)
                        $null = New-Item -ItemType Directory -Path $Folder
                    } Else {
                        Get-ChildItem -LiteralPath $Folder -Force | ForEach-Object { [System.IO.File]::Delete($_.FullName) }
                    }
                } Else {
                    $global:OZOTestMountAcl.Add((Get-Acl -LiteralPath $Folder))
                    [System.IO.File]::WriteAllText((Join-Path -Path $Folder -ChildPath "setup.exe"), "fake")
                }
            }
            [PSCustomObject]@{ ExitCode = 0 }
        }
    }
    AfterEach {
        $Env:USERPROFILE = $script:RealEnvironment.USERPROFILE
        $Env:SystemDrive = $script:RealEnvironment.SystemDrive
        ${Env:ProgramFiles(x86)} = $script:RealEnvironment.ProgramFilesX86
    }

    Describe "Lab folder" {
        It "uses ozo-lab by default when it exists" {
            $Root = New-TestHost -LabFolder "ozo-lab"
            $null = New-Item -ItemType Directory -Path (Join-Path -Path $Root -ChildPath "ozo-ad-lab")
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Mount-DiskImage -Times 1 -Exactly -ParameterFilter { $ImagePath -eq (Join-Path -Path $Root -ChildPath "ozo-lab\ISO\microsoft-windows-client-evaluation.iso") }
            Get-LogText | Should -Not -Match "earlier version"
        }
        It "falls back to ozo-ad-lab, and logs it, when only that folder exists" {
            $Root = New-TestHost -LabFolder "ozo-ad-lab"
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Mount-DiskImage -Times 1 -Exactly -ParameterFilter { $ImagePath -eq (Join-Path -Path $Root -ChildPath "ozo-ad-lab\ISO\microsoft-windows-server-evaluation.iso") }
            Get-LogText | Should -Match ([Regex]::Escape("Using " + (Join-Path -Path $Root -ChildPath "ozo-ad-lab") + " from an earlier version of the lab"))
        }
        It "uses an explicit folder exactly, without the fallback, through -<_>" -ForEach @("OZOADLabDir", "OZOLabDir") {
            $Root = New-TestHost -LabFolder "ozo-ad-lab"
            $Missing = Join-Path -Path $Root -ChildPath "elsewhere"
            $Arguments = @{}
            $Arguments[$_] = $Missing
            & $script:ScriptUnderTest @Arguments
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly
            Get-LogText | Should -Match ([Regex]::Escape((Join-Path -Path $Missing -ChildPath "ISO\microsoft-windows-client-evaluation.iso") + " does not exist"))
        }
        It "reports the missing ozo-lab folder when neither folder exists" {
            $Root = New-TestHost -LabFolder ""
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly
            Get-LogText | Should -Match ([Regex]::Escape((Join-Path -Path $Root -ChildPath "ozo-lab\Builds\Client") + " does not exist"))
        }
    }

    Describe "WhatIf" {
        It "builds nothing and says so for both ISOs" {
            $null = New-TestHost
            & $script:ScriptUnderTest -WhatIf
            ForEach ($Command in @("Mount-DiskImage", "Copy-Item", "Move-Item", "Export-WindowsImage", "Start-Process", "Unblock-File")) {
                Should -Invoke -CommandName $Command -Times 0 -Exactly
            }
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: not built"
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: not built"
        }
    }

    Describe "oscdimg" {
        It "quotes every path, so paths with spaces work" {
            $Root = New-TestHost
            & $script:ScriptUnderTest
            $Build = Join-Path -Path $Root -ChildPath "ozo-lab\Builds\Client"
            $Expected = '-u2 -udfver102 -t -lOZO-AD-Lab-Client -b"' + (Join-Path -Path $Build -ChildPath "efi\microsoft\boot\efisys.bin") + '" "' + $Build + '" "' + (Join-Path -Path $Root -ChildPath "ozo-lab\ISO\OZO-AD-Lab-Client.iso") + '"'
            Should -Invoke -CommandName Start-Process -Times 1 -Exactly -ParameterFilter { "$ArgumentList" -eq $Expected -and $Wait.IsPresent -and $PassThru.IsPresent }
        }
        It "moves each ISO to Downloads when oscdimg succeeds" {
            $Root = New-TestHost
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Move-Item -Times 1 -Exactly -ParameterFilter { $Destination -eq (Join-Path -Path $Root -ChildPath "Users\tester\Downloads\OZO-AD-Lab-Server.iso") }
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Success"
        }
        It "regression: reports a nonzero oscdimg exit code and doesn't move the ISO" {
            $null = New-TestHost
            $global:OZOTestExitCode = 5
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match "oscdimg failed with exit code 5"
            $global:LASTEXITCODE | Should -Be 1
            Get-LogText | Should -Not -Match "results: Success"
            Should -Invoke -CommandName Move-Item -Times 0 -Exactly -ParameterFilter { "$Destination" -like "*Downloads*" }
        }
        It "reports a missing oscdimg and builds nothing" {
            $null = New-TestHost -WithOscdimg $false
            & $script:ScriptUnderTest
            Get-LogText | Should -Match "oscdimg.exe not found"
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly
        }
    }

    Describe "Defect fixes in 1.1.0" {
        It "regression: dismounts the source ISO when a step after mounting fails" {
            $null = New-TestHost
            Mock -CommandName Get-Volume -MockWith { Write-Error -Message "Injected volume failure" }
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Mount-DiskImage -Times 2 -Exactly
            Should -Invoke -CommandName Dismount-DiskImage -Times 2 -Exactly
            Get-LogText | Should -Match "Failed to mount"
        }
        It "dismounts each source ISO exactly once when a step after copying fails, reports the export failure and exits with 1" {
            $null = New-TestHost
            Mock -CommandName Export-WindowsImage -MockWith { Write-Error -Message "Injected export failure" }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Dismount-DiskImage -Times 2 -Exactly
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Failed to export Index 1 from .*Injected export failure"
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: Failed to export Index 2 from .*Injected export failure"
            Get-LogText | Should -Not -Match "results: Success"
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly -ParameterFilter { $FilePath -like "*\oscdimg.exe" }
            $global:LASTEXITCODE | Should -Be 1
        }
        It "dismounts the source ISO when copying its contents fails" {
            $null = New-TestHost
            Mock -CommandName Copy-Item -MockWith { Write-Error -Message "Injected copy failure" }
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Dismount-DiskImage -Times 2 -Exactly
            Should -Invoke -CommandName Move-Item -Times 0 -Exactly
        }
        It "regression: never appends to an install.wim that is already in the build folder, and leaves that file alone" {
            $Root = New-TestHost
            # Move-Item is mocked, so a file planted here stays where the export would write
            $Existing = Join-Path -Path $Root -ChildPath "ozo-lab\Builds\Client\sources\install.wim"
            $null = New-Item -ItemType Directory -Path (Split-Path -Path $Existing -Parent) -Force
            Set-Content -LiteralPath $Existing -Value "not ours"
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Export-WindowsImage -Times 0 -Exactly -ParameterFilter { $DestinationImagePath -eq $Existing }
            Should -Invoke -CommandName Export-WindowsImage -Times 1 -Exactly
            Get-Content -LiteralPath $Existing | Should -Be "not ours"
            Get-LogText | Should -Match "would append to it"
            $global:LASTEXITCODE | Should -Be 1
        }
        It "regression: exits with <ExitCode> when <Case>" -ForEach @(
            @{ Case = "both ISOs are built"; Setup = { $null = New-TestHost }; Arguments = @{}; ExitCode = 0 }
            @{ Case = "-WhatIf is used"; Setup = { $null = New-TestHost }; Arguments = @{ WhatIf = $true }; ExitCode = 0 }
            @{ Case = "the lab folder is missing"; Setup = { $null = New-TestHost -LabFolder "" }; Arguments = @{}; ExitCode = 1 }
            @{ Case = "oscdimg is missing"; Setup = { $null = New-TestHost -WithOscdimg $false }; Arguments = @{}; ExitCode = 1 }
            @{ Case = "mounting fails"; Setup = { $null = New-TestHost; Mock -CommandName Mount-DiskImage -MockWith { Write-Error -Message "Injected mount failure" } }; Arguments = @{}; ExitCode = 1 }
        ) {
            . $Setup
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest @Arguments
            $global:LASTEXITCODE | Should -Be $ExitCode
        }
        It "regression: skips a custom ISO that already exists in <Where>, says so, and exits with 0 (D6)" -ForEach @(
            @{ Where = "the Downloads folder"; Relative = "Users\tester\Downloads\OZO-AD-Lab-Client.iso" }
            @{ Where = "the lab's ISO folder"; Relative = "ozo-lab\ISO\OZO-AD-Lab-Client.iso" }
        ) {
            $Root = New-TestHost
            $Existing = Join-Path -Path $Root -ChildPath $Relative
            Set-Content -LiteralPath $Existing -Value "earlier run"
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            $global:LASTEXITCODE | Should -Be 0
            Get-LogText | Should -Match ([Regex]::Escape("OZO-AD-Lab-Client results: Skipped, because " + $Existing + " already exists"))
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: Success"
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly -ParameterFilter { $ImagePath -like "*client-evaluation.iso" }
            Get-Content -LiteralPath $Existing | Should -Be "earlier run"
        }
        It "regression: exits with 0 on a rerun after both ISOs were built (D6)" {
            $Root = New-TestHost
            ForEach ($Name in @("OZO-AD-Lab-Client.iso", "OZO-AD-Lab-Server.iso")) { Set-Content -LiteralPath (Join-Path -Path $Root -ChildPath ("Users\tester\Downloads\" + $Name)) -Value "earlier run" }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            $global:LASTEXITCODE | Should -Be 0
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly
        }
        It "regression: unblocks each custom ISO it finds in Downloads before reporting it skipped" {
            $Root = New-TestHost
            ForEach ($Name in @("OZO-AD-Lab-Client.iso", "OZO-AD-Lab-Server.iso")) { Set-Content -LiteralPath (Join-Path -Path $Root -ChildPath ("Users\tester\Downloads\" + $Name)) -Value "earlier run" }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            ForEach ($Name in @("OZO-AD-Lab-Client.iso", "OZO-AD-Lab-Server.iso")) {
                $Expected = Join-Path -Path $Root -ChildPath ("Users\tester\Downloads\" + $Name)
                Should -Invoke -CommandName Unblock-File -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $Expected }
            }
            Should -Invoke -CommandName Unblock-File -Times 2 -Exactly
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Skipped"
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: Skipped"
            $global:LASTEXITCODE | Should -Be 0
        }
        It "doesn't unblock a custom ISO found only in the lab's ISO folder, which isn't handed over" {
            $Root = New-TestHost
            Set-Content -LiteralPath (Join-Path -Path $Root -ChildPath "ozo-lab\ISO\OZO-AD-Lab-Client.iso") -Value "earlier run"
            & $script:ScriptUnderTest
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Skipped"
            Should -Invoke -CommandName Unblock-File -Times 0 -Exactly -ParameterFilter { "$LiteralPath$Path" -like "*\ozo-lab\ISO\*" }
        }
        It "regression: reports a failed unblock of a custom ISO found in Downloads instead of skipping it, with the exact Unblock-File command, and exits with 1" {
            # A path with a single quote and wildcard characters checks that the command quotes it correctly
            $Root = New-TestHost -RootSuffix " O'Brien [1]"
            $Existing = Join-Path -Path $Root -ChildPath "Users\tester\Downloads\OZO-AD-Lab-Client.iso"
            Set-Content -LiteralPath $Existing -Value "earlier run"
            Mock -CommandName Unblock-File -MockWith { Write-Error -Message "Injected unblock failure" } -ParameterFilter { $LiteralPath -eq $Existing }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match ([Regex]::Escape("OZO-AD-Lab-Client results: Failed to unblock " + $Existing + ", which already exists from an earlier run, with error ") + ".*Injected unblock failure" + [Regex]::Escape("; run Unblock-File -LiteralPath '" + $Existing.Replace("'", "''") + "', or move or delete it and run this script again"))
            Get-LogText | Should -Not -Match "OZO-AD-Lab-Client results: Skipped"
            # The failure doesn't trigger a build over the existing file, and the server ISO is still built
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly -ParameterFilter { $ImagePath -like "*client-evaluation.iso" }
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: Success"
            Get-Content -LiteralPath $Existing | Should -Be "earlier run"
            $global:LASTEXITCODE | Should -Be 1
        }
        It "still exits with 1 when one ISO is skipped and the other can't be built" {
            $Root = New-TestHost -WithOscdimg $false
            Set-Content -LiteralPath (Join-Path -Path $Root -ChildPath "Users\tester\Downloads\OZO-AD-Lab-Client.iso") -Value "earlier run"
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            $global:LASTEXITCODE | Should -Be 1
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Skipped"
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: .*oscdimg.exe not found"
        }
        It "regression: builds both ISOs when every path contains the wildcard characters [ and ], and passes the ISO to Move-Item literally" {
            # Test-Path -Path would read [1] as a character class, so the lab, ADK and source paths would look missing
            $Root = New-TestHost -RootSuffix " [1]"
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Not -Match "does not exist|not found"
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Success"
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: Success"
            Should -Invoke -CommandName Move-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq (Join-Path -Path $Root -ChildPath "ozo-lab\ISO\OZO-AD-Lab-Client.iso") -and $Destination -eq (Join-Path -Path $Root -ChildPath "Users\tester\Downloads\OZO-AD-Lab-Client.iso") }
            $global:LASTEXITCODE | Should -Be 0
        }
        It "still loads its classes without building anything when dot-sourced" {
            $null = New-TestHost
            $Loaded = & {
                . $script:ScriptUnderTest
                [Main] -as [Type]
                [OzoISO] -as [Type]
            }
            @($Loaded | Where-Object { $null -ne $_ }).Count | Should -Be 2
            Should -Invoke -CommandName New-OZOLogger -Times 0 -Exactly
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly
        }
    }

    Describe "Image export" {
        It "exports index <Index> of <Lab>'s evaluation WIM back into Builds\<Lab>\sources\install.wim" -ForEach @(
            @{ Lab = "Client"; Index = 1; WIMFolder = "Windows Client" }
            @{ Lab = "Server"; Index = 2; WIMFolder = "Windows Server" }
        ) {
            $Root = New-TestHost
            $Source = Join-Path -Path $Root -ChildPath ("ozo-lab\WIM\" + $WIMFolder + "\install.wim")
            $Destination = Join-Path -Path $Root -ChildPath ("ozo-lab\Builds\" + $Lab + "\sources\install.wim")
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Export-WindowsImage -Times 2 -Exactly
            Should -Invoke -CommandName Export-WindowsImage -Times 1 -Exactly -ParameterFilter { $SourceIndex -eq $Index -and $SourceImagePath -eq $Source -and $DestinationImagePath -eq $Destination }
        }
    }

    Describe "Mount folder (D8)" {
        It "regression: mounts each evaluation ISO without a drive letter at a folder in Mount named after it, copies from there, and removes the mount point and its folder before dismounting" {
            $Root = New-TestHost
            & $script:ScriptUnderTest
            ForEach ($Name in @("microsoft-windows-client-evaluation", "microsoft-windows-server-evaluation")) {
                $ISO = Join-Path -Path $Root -ChildPath ("ozo-lab\ISO\" + $Name + ".iso")
                $MountPoint = Join-Path -Path $Root -ChildPath ("ozo-lab\Mount\" + $Name)
                Should -Invoke -CommandName Mount-DiskImage -Times 1 -Exactly -ParameterFilter { $ImagePath -eq $ISO -and $NoDriveLetter.IsPresent }
                # The volume is attached, then detached, at the folder, quoted and without a trailing backslash
                $global:OZOTestMountVol | Should -Contain ('"' + $MountPoint + '" \\?\Volume{00000000-0000-0000-0000-000000000001}\')
                $global:OZOTestMountVol | Should -Contain ('"' + $MountPoint + '" /D')
                Should -Invoke -CommandName Copy-Item -Times 1 -Exactly -ParameterFilter { @($LiteralPath) -contains (Join-Path -Path $MountPoint -ChildPath "setup.exe") -and $Recurse.IsPresent }
                Test-Path -LiteralPath $MountPoint | Should -BeFalse
            }
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly -ParameterFilter { -not $NoDriveLetter.IsPresent }
            Should -Invoke -CommandName Dismount-DiskImage -Times 2 -Exactly
            # The Mount folder itself stays, and only the client and server mount points were used
            Test-Path -LiteralPath (Join-Path -Path $Root -ChildPath "ozo-lab\Mount") -PathType Container | Should -BeTrue
            $global:OZOTestMountVol.Count | Should -Be 4
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Success"
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: Success"
        }
        It "creates the mount point folder with only inherited permissions, so it keeps Mount's admin-only access" {
            $null = New-TestHost
            & $script:ScriptUnderTest
            $global:OZOTestMountAcl.Count | Should -Be 2
            ForEach ($Acl in $global:OZOTestMountAcl) {
                $Acl.AreAccessRulesProtected | Should -BeFalse
                @($Acl.Access | Where-Object { $_.IsInherited -eq $false }).Count | Should -Be 0
            }
        }
        It "removes the mount point and dismounts when copying fails, and leaves Mount empty" {
            $Root = New-TestHost
            Mock -CommandName Copy-Item -MockWith { Write-Error -Message "Injected copy failure" }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            @($global:OZOTestMountVol | Where-Object { $_ -like "* /D" }).Count | Should -Be 2
            Should -Invoke -CommandName Dismount-DiskImage -Times 2 -Exactly
            @(Get-ChildItem -LiteralPath (Join-Path -Path $Root -ChildPath "ozo-lab\Mount") -Force).Count | Should -Be 0
            Get-LogText | Should -Match "Failed to copy source ISO"
            $global:LASTEXITCODE | Should -Be 1
        }
        It "dismounts and removes the folder when mountvol can't attach the volume, and exits with 1" {
            $Root = New-TestHost
            Mock -CommandName Start-Process -ParameterFilter { $FilePath -like "*\mountvol.exe" } -MockWith { $global:OZOTestMountVol.Add("$ArgumentList"); [PSCustomObject]@{ ExitCode = 5 } }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match ([Regex]::Escape("OZO-AD-Lab-Client results: Failed to mount " + (Join-Path -Path $Root -ChildPath "ozo-lab\ISO\microsoft-windows-client-evaluation.iso") + " at " + (Join-Path -Path $Root -ChildPath "ozo-lab\Mount\microsoft-windows-client-evaluation")) + ".*mountvol exited with 5")
            # Nothing was attached, so nothing is detached, but each image is dismounted and nothing is copied
            @($global:OZOTestMountVol | Where-Object { $_ -like "* /D" }).Count | Should -Be 0
            Should -Invoke -CommandName Dismount-DiskImage -Times 2 -Exactly
            Should -Invoke -CommandName Copy-Item -Times 0 -Exactly
            @(Get-ChildItem -LiteralPath (Join-Path -Path $Root -ChildPath "ozo-lab\Mount") -Force).Count | Should -Be 0
            $global:LASTEXITCODE | Should -Be 1
        }
        It "reports a mount point that can't be removed, still dismounts, builds nothing and exits with 1" {
            $Root = New-TestHost
            Mock -CommandName Start-Process -ParameterFilter { $FilePath -like "*\mountvol.exe" -and "$ArgumentList" -like "* /D" } -MockWith { $global:OZOTestMountVol.Add("$ArgumentList"); [PSCustomObject]@{ ExitCode = 2 } }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            $MountPoint = Join-Path -Path $Root -ChildPath "ozo-lab\Mount\microsoft-windows-client-evaluation"
            Get-LogText | Should -Match ([Regex]::Escape("Failed to remove the mount point " + $MountPoint + " (mountvol exited with 2); run mountvol """ + $MountPoint + """ /D in an Administrator session"))
            Should -Invoke -CommandName Dismount-DiskImage -Times 2 -Exactly
            Should -Invoke -CommandName Export-WindowsImage -Times 0 -Exactly
            Get-LogText | Should -Not -Match "results: Success"
            $global:LASTEXITCODE | Should -Be 1
        }
        It "regression: removes a stale mount point left by an interrupted run, without touching what it led to, then builds the ISO" {
            $Root = New-TestHost
            # A junction stands in for the stale mount point; it is a reparse point like a volume mount point, and an unelevated test can create it
            $Target = Join-Path -Path $Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            Set-Content -LiteralPath (Join-Path -Path $Target -ChildPath "keep.txt") -Value "keep"
            $MountPoint = Join-Path -Path $Root -ChildPath "ozo-lab\Mount\microsoft-windows-client-evaluation"
            $null = New-Item -ItemType Junction -Path $MountPoint -Target $Target
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            # The stale mount point is removed before the new one is attached
            $global:OZOTestMountVol[0] | Should -Be ('"' + $MountPoint + '" /D')
            $global:OZOTestMountVol[1] | Should -BeLike ('"' + [WildcardPattern]::Escape($MountPoint) + '" \\?\Volume*')
            Get-LogText | Should -Match ([Regex]::Escape("Found the mount point " + $MountPoint + " left by an interrupted earlier run; removing it"))
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: .*Success"
            Get-Content -LiteralPath (Join-Path -Path $Target -ChildPath "keep.txt") | Should -Be "keep"
            $global:LASTEXITCODE | Should -Be 0
        }
        It "refuses to mount when a stale mount point can't be removed, and exits with 1" {
            $Root = New-TestHost
            $Target = Join-Path -Path $Root -ChildPath "elsewhere"
            $null = New-Item -ItemType Directory -Path $Target
            $MountPoint = Join-Path -Path $Root -ChildPath "ozo-lab\Mount\microsoft-windows-client-evaluation"
            $null = New-Item -ItemType Junction -Path $MountPoint -Target $Target
            Mock -CommandName Start-Process -ParameterFilter { $FilePath -like "*\mountvol.exe" -and "$ArgumentList" -like "* /D" } -MockWith { $global:OZOTestMountVol.Add("$ArgumentList"); [PSCustomObject]@{ ExitCode = 2 } }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match ([Regex]::Escape("OZO-AD-Lab-Client results: Found the mount point " + $MountPoint + " left by an interrupted earlier run; removing it;Failed to remove the mount point " + $MountPoint))
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly -ParameterFilter { $ImagePath -like "*client-evaluation.iso" }
            $global:LASTEXITCODE | Should -Be 1
        }
        It "dismounts an evaluation ISO that is already mounted before mounting it at the folder" {
            $Root = New-TestHost
            $ISO = Join-Path -Path $Root -ChildPath "ozo-lab\ISO\microsoft-windows-client-evaluation.iso"
            $global:OZOTestAttached[$ISO] = $true
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match ([Regex]::Escape("OZO-AD-Lab-Client results: " + $ISO + " was already mounted; dismounting it;Success"))
            Should -Invoke -CommandName Dismount-DiskImage -Times 2 -Exactly -ParameterFilter { $ImagePath -eq $ISO }
            $global:LASTEXITCODE | Should -Be 0
        }
        It "refuses a mount point folder that isn't empty, and leaves its contents alone" {
            $Root = New-TestHost
            $MountPoint = Join-Path -Path $Root -ChildPath "ozo-lab\Mount\microsoft-windows-client-evaluation"
            $null = New-Item -ItemType Directory -Path $MountPoint
            Set-Content -LiteralPath (Join-Path -Path $MountPoint -ChildPath "keep.txt") -Value "keep"
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match ([Regex]::Escape("OZO-AD-Lab-Client results: " + $MountPoint + " isn't empty"))
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly -ParameterFilter { $ImagePath -like "*client-evaluation.iso" }
            Get-Content -LiteralPath (Join-Path -Path $MountPoint -ChildPath "keep.txt") | Should -Be "keep"
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: Success"
            $global:LASTEXITCODE | Should -Be 1
        }
        It "reuses an empty mount point folder left by an interrupted run" {
            $Root = New-TestHost
            $MountPoint = Join-Path -Path $Root -ChildPath "ozo-lab\Mount\microsoft-windows-client-evaluation"
            $null = New-Item -ItemType Directory -Path $MountPoint
            & $script:ScriptUnderTest
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Success"
            Test-Path -LiteralPath $MountPoint | Should -BeFalse
        }
        It "reports a missing Mount folder, doesn't create it, builds nothing and exits with 1" {
            $Root = New-TestHost
            $Mount = Join-Path -Path $Root -ChildPath "ozo-lab\Mount"
            Remove-Item -LiteralPath $Mount
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match ([Regex]::Escape($Mount + " does not exist; run ozo-lab-implement-prerequisites -Customization, which creates it"))
            Should -Invoke -CommandName Mount-DiskImage -Times 0 -Exactly
            Test-Path -LiteralPath $Mount | Should -BeFalse
            $global:LASTEXITCODE | Should -Be 1
        }
    }

    Describe "Failure paths" {
        It "reports a failed move of the custom ISO to Downloads, doesn't try to unblock it, doesn't report Success and exits with 1" {
            $null = New-TestHost
            Mock -CommandName Move-Item -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { "$Destination" -like "*\Downloads\*" }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Failed to move the custom ISO from .* with error .*Injected failure"
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: Failed to move the custom ISO from .* with error .*Injected failure"
            Get-LogText | Should -Not -Match "results: Success"
            Should -Invoke -CommandName Unblock-File -Times 0 -Exactly
            # oscdimg ran, so only the last step failed
            Should -Invoke -CommandName Start-Process -Times 2 -Exactly -ParameterFilter { $FilePath -like "*\oscdimg.exe" }
            $global:LASTEXITCODE | Should -Be 1
        }
        It "regression: reports a failed Unblock-File after the move as an unblock failure, not a failed move, and exits with 1" {
            $Root = New-TestHost
            Mock -CommandName Unblock-File -MockWith { Write-Error -Message "Injected unblock failure" }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            ForEach ($Label in @("OZO-AD-Lab-Client", "OZO-AD-Lab-Server")) {
                $Moved = Join-Path -Path $Root -ChildPath ("Users\tester\Downloads\" + $Label + ".iso")
                Get-LogText | Should -Match ([Regex]::Escape($Label + " results: Failed to unblock " + $Moved + ", after moving it to your Downloads folder, with error ") + ".*Injected unblock failure" + [Regex]::Escape("; run this script again to unblock it, or run Unblock-File -LiteralPath '" + $Moved + "'"))
            }
            Get-LogText | Should -Not -Match "Failed to move"
            Get-LogText | Should -Not -Match "results: Success"
            # The move to Downloads ran for both ISOs, and the unblock was tried on the moved file
            Should -Invoke -CommandName Move-Item -Times 2 -Exactly -ParameterFilter { "$Destination" -like "*\Downloads\*" }
            Should -Invoke -CommandName Unblock-File -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq (Join-Path -Path $Root -ChildPath "Users\tester\Downloads\OZO-AD-Lab-Client.iso") }
            $global:LASTEXITCODE | Should -Be 1
        }
        It "exports nothing and exits with 1 when the install WIM can't be moved to the WIM folder" {
            $Root = New-TestHost
            Mock -CommandName Move-Item -MockWith { Write-Error -Message "Injected failure" } -ParameterFilter { "$LiteralPath" -like "*\sources\install.wim" }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match ([Regex]::Escape("OZO-AD-Lab-Client results: Failed to move " + (Join-Path -Path $Root -ChildPath "ozo-lab\Builds\Client\sources\install.wim") + " to " + (Join-Path -Path $Root -ChildPath "ozo-lab\WIM\Windows Client")))
            Get-LogText | Should -Not -Match "results: Success"
            Should -Invoke -CommandName Export-WindowsImage -Times 0 -Exactly
            Should -Invoke -CommandName Start-Process -Times 0 -Exactly -ParameterFilter { $FilePath -like "*\oscdimg.exe" }
            $global:LASTEXITCODE | Should -Be 1
        }
        It "reports a failed dismount, builds nothing, doesn't report Success and exits with 1" {
            $null = New-TestHost
            Mock -CommandName Dismount-DiskImage -MockWith { Write-Error -Message "Injected failure" }
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Failed to dismount "
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: Failed to dismount "
            Get-LogText | Should -Not -Match "results: Success"
            # The Finally block tries again, because the ISO is still recorded as mounted
            Should -Invoke -CommandName Dismount-DiskImage -Times 4 -Exactly
            Should -Invoke -CommandName Export-WindowsImage -Times 0 -Exactly
            $global:LASTEXITCODE | Should -Be 1
        }
    }
}
