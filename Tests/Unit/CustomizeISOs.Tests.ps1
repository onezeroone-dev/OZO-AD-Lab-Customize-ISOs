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
            $null = New-Item -Path ("Function:\global:" + $Name) -Value ([ScriptBlock]::Create('[CmdletBinding()] Param ($ImagePath, $SourceImagePath, $SourceIndex, $DestinationImagePath, [Parameter(ValueFromPipeline = $true)]$DiskImage) Process { throw "Stub" }')) -Force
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
        Param ([String]$LabFolder = "ozo-lab", [Boolean]$WithOscdimg = $true)
        # Use a root with a space, so the oscdimg quoting is exercised
        $Root = Join-Path -Path $TestDrive -ChildPath ("host " + [Guid]::NewGuid().Guid.Substring(0, 8))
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
    Remove-Variable -Name OZOTestStubNames, OZOTestLog, OZOTestExitCode -Scope Global -ErrorAction SilentlyContinue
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
        Mock -CommandName Mount-DiskImage -MockWith { }
        # Return a client-only CIM instance, so it binds to Get-Volume's typed pipeline parameter as the real object does
        Mock -CommandName Get-DiskImage -MockWith { New-CimInstance -ClassName MSFT_DiskImage -Namespace root/Microsoft/Windows/Storage -ClientOnly -Property @{ ImagePath = [String]$ImagePath } }
        # Return a drive letter that exists (the Windows drive; the tests never change SystemRoot), because Join-Path checks the drive; Copy-Item is mocked, so nothing is read from it
        Mock -CommandName Get-Volume -MockWith { [PSCustomObject]@{ DriveLetter = $Env:SystemRoot.Substring(0, 1) } }
        Mock -CommandName Copy-Item -MockWith { }
        Mock -CommandName Dismount-DiskImage -MockWith { }
        Mock -CommandName Move-Item -MockWith { }
        Mock -CommandName Export-WindowsImage -MockWith { }
        Mock -CommandName Unblock-File -MockWith { }
        Mock -CommandName Start-Process -MockWith { [PSCustomObject]@{ ExitCode = $global:OZOTestExitCode } }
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
        It "dismounts each source ISO exactly once when a step after copying fails" {
            $null = New-TestHost
            Mock -CommandName Export-WindowsImage -MockWith { Write-Error -Message "Injected export failure" }
            & $script:ScriptUnderTest
            Should -Invoke -CommandName Dismount-DiskImage -Times 2 -Exactly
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
        It "still exits with 1 when one ISO is skipped and the other can't be built" {
            $Root = New-TestHost -WithOscdimg $false
            Set-Content -LiteralPath (Join-Path -Path $Root -ChildPath "Users\tester\Downloads\OZO-AD-Lab-Client.iso") -Value "earlier run"
            $global:LASTEXITCODE = -1
            & $script:ScriptUnderTest
            $global:LASTEXITCODE | Should -Be 1
            Get-LogText | Should -Match "OZO-AD-Lab-Client results: Skipped"
            Get-LogText | Should -Match "OZO-AD-Lab-Server results: .*oscdimg.exe not found"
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
}
