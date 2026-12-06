#Requires -Version 5.1
#Requires -Modules @{ModuleName="OZOLogger";ModuleVersion="1.1.0"}
#Requires -RunAsAdministrator

<#PSScriptInfo
    .VERSION 1.1.0
    .GUID 107291d5-0444-4f57-b173-8578b222576b
    .AUTHOR Andy Lievertz <alievertz@onezeroone.dev>
    .COMPANYNAME One Zero One
    .COPYRIGHT Copyright (C) 2025-2026 Andy Lievertz. Released under the GNU General Public License, version 2 only (GPL-2.0-only).
    .TAGS
    .LICENSEURI https://github.com/onezeroone-dev/OZO-AD-Lab-Customize-ISOs/blob/main/LICENSE
    .PROJECTURI https://github.com/onezeroone-dev/OZO-AD-Lab-Customize-ISOs
    .ICONURI
    .EXTERNALMODULEDEPENDENCIES
    .REQUIREDSCRIPTS
    .EXTERNALSCRIPTDEPENDENCIES
    .RELEASENOTES https://github.com/onezeroone-dev/OZO-AD-Lab-Customize-ISOs/blob/main/CHANGELOG.md
#>

<#
    .SYNOPSIS
    See description.
    .DESCRIPTION
    Customizes Microsoft installer ISOs for user with the One Zero One AD Lab.
    .PARAMETER OZOADLabDir
    Location of the lab folder that ozo-lab-implement-prerequisites -Customization creates. The alias is OZOLabDir. If you don't give it, the script uses $Env:SystemDrive\ozo-lab, or $Env:SystemDrive\ozo-ad-lab from earlier versions if only that folder exists.
    .PARAMETER WhatIf
    Shows which ISOs the script would build, without building anything.
    .PARAMETER Confirm
    Prompts you for confirmation before building each ISO.
    .LINK
    https://github.com/onezeroone-dev/OZO-AD-Lab-Customize-ISOs/blob/main/README.md
#>

# PARAMETERS
[CmdletBinding(SupportsShouldProcess = $true)] Param(
    [Parameter(Mandatory=$false,HelpMessage="Path to the OZO Lab directory")][Alias("OZOLabDir")][String]$OZOADLabDir = (Join-Path -Path $Env:SystemDrive -ChildPath "ozo-lab")
)

# CLASSES
Class Main {
    # PROPERTIES: Strings
    [String] $downloadsDirectory = $null
    [String] $ozoADLabDirectory  = $null
    # PROPERTIES: PSCustomObjects
    [PSCustomObject] $ozoLogger = $null
    # PROPERTIES: PSCustomObject Lists
    [System.Collections.Generic.List[PSCustomObject]] $ozoISOs = @()
    # PROPERTIES: Int32s
    [Int32] $ExitCode = 0
    # METHODS: Constructor method
    Main($OZOADLabDir,$DirBound,$Cmdlet) {
        # Set properties
        $this.downloadsDirectory = (Join-Path -Path $Env:USERPROFILE -ChildPath "Downloads")
        # Create a ozoLogger object
        $this.ozoLogger = (New-OZOLogger)
        # Log a process start message
        $this.ozoLogger.Write("Process starting.","Information")
        # Choose the lab folder; an explicit -OZOADLabDir is used exactly
        $this.ozoADLabDirectory = [Main]::ResolveLabDir($DirBound,$OZOADLabDir,(Join-Path -Path $Env:SystemDrive -ChildPath "ozo-lab"),(Join-Path -Path $Env:SystemDrive -ChildPath "ozo-ad-lab"))
        # Determine if the folder from earlier versions is used
        If ($this.ozoADLabDirectory -ne $OZOADLabDir) {
            # Earlier folder is used; log it
            $this.ozoLogger.Write(("Using " + $this.ozoADLabDirectory + " from an earlier version of the lab, because " + $OZOADLabDir + " doesn't exist."),"Information")
        }
        # Determine if ShouldProcess confirms building the client ISO
        If ($Cmdlet.ShouldProcess("OZO-AD-Lab-Client.iso","Build custom ISO")) {
            # Process the client ISO
            $this.ozoISOs.Add(([OzoISO]::new(
                "OZO-AD-Lab-Client",                                                                                # CustomISOLabel
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "Builds\Client"),                              # CustomISOBUildDir
                (Join-Path -Path $this.downloadsDirectory -ChildPath "OZO-AD-Lab-Client.iso"),                      # CustomISOMovePath
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "Mount"),                                      # CustomISOMountDir
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "ISO\OZO-AD-Lab-Client.iso"),                  # CustomISOOutputPath
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "WIM\Windows Client"),                         # CustomWIMDir
                1,                                                                                                  # SourceIndex
                (Join-Path -Path $this.ozoADLabDirectory -ChildPath "ISO\microsoft-windows-client-evaluation.iso")  # SourceISOPath
            )))
        } Else {
            # ShouldProcess does not confirm; log it
            $this.ozoLogger.Write("OZO-AD-Lab-Client results: not built, because -WhatIf was used or the confirmation was declined.","Information")
        }
        # Determine if ShouldProcess confirms building the server ISO
        If ($Cmdlet.ShouldProcess("OZO-AD-Lab-Server.iso","Build custom ISO")) {
            # Process the server ISO
            $this.ozoISOs.Add(([OzoISO]::new(
                "OZO-AD-Lab-Server",                                                                                # CustomISOLabel
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "Builds\Server"),                              # CustomISOBuildDir
                (Join-Path -Path $this.downloadsDirectory -ChildPath "OZO-AD-Lab-Server.iso"),                      # CustomISOMovePath
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "Mount"),                                      # CustomISOMountDir
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "ISO\OZO-AD-Lab-Server.iso"),                  # CustomISOOutputPath
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "WIM\Windows Server"),                         # CustomWIMDir
                2,                                                                                                  # SourceIndex
                (Join-Path -Path $this.ozoADLabDirectory -ChildPath "ISO\microsoft-windows-server-evaluation.iso")  # SourceISOPath
            )))
        } Else {
            # ShouldProcess does not confirm; log it
            $this.ozoLogger.Write("OZO-AD-Lab-Server results: not built, because -WhatIf was used or the confirmation was declined.","Information")
        }
        # Iterate over ISOs
        ForEach ($ozoISO in $this.ozoISOs) {
            # Log the results for the current ISO
            $this.ozoLogger.Write(($ozoISO.CustomIsoLabel + " results: " + ($ozoISO.Messages -Join(";"))),"Information")
            # Determine if the ISO was not built; set the exit code to 1
            If ($ozoISO.Succeeded -eq $false) {
                $this.ExitCode = 1
            }
        }
        # Log a process end message
        $this.ozoLogger.Write("Process complete.","Information")
    }
    # METHODS: Resolve lab directory static method
    static [String] ResolveLabDir([Boolean]$Bound,[String]$Requested,[String]$DefaultDir,[String]$LegacyDir) {
        # Determine if the folder was given, or the requested folder exists; use it
        If ($Bound -eq $true -Or (Test-Path -LiteralPath $Requested -PathType Container) -eq $true) {
            return $Requested
        }
        # Determine if the requested folder is the default and only the earlier folder exists; use the earlier folder
        If ($Requested -eq $DefaultDir -And (Test-Path -LiteralPath $LegacyDir -PathType Container) -eq $true) {
            return $LegacyDir
        }
        # Neither exists; return the requested folder, so validation reports it
        return $Requested
    }
}

Class OzoISO {
    # PROPERTIES: Booleans
    [Boolean] $Mounted = $false
    [Boolean] $Proceed = $true
    [Boolean] $Succeeded = $false
    [Boolean] $Validates = $true
    # PROPERTIES: Int16s
    [Int16] $sourceIndex = $null
    # PROPERTIES: Strings
    [String]  $customISOLabel      = $null
    [String]  $mountDrive          = $null
    # PROPERTIES: Lists
    [System.Collections.Generic.List[String]] $Messages = @()
    # METHODS: Constructor method
    OzoISO($CustomISOLabel,$CustomISOBuildDir,$CustomISOMovePath,$CustomISOMountDir,$CustomISOOutputPath,$CustomWIMDir,$SourceIndex,$SourceISOPath) {
        # Set properties
        $this.customISOLabel = $CustomISOLabel
        # Local variables
        [String] $OscdImgExePath = (Join-Path -Path ${Env:ProgramFiles(x86)} -ChildPath "Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe")
        # Determine if ISO validates
        If ($this.ValidateISO($CustomISOBuildDir,$CustomISOMovePath,$CustomISOOutputPath,$OscdImgExePath,$SourceISOPath) -eq $true) {
            # ISO validates; try to build it, and dismount the source ISO in Finally, so a failure at any step never leaves it mounted
            Try {
                # Determine if the source ISO mounts
                If ($this.MountISO($SourceISOPath) -eq $true) {
                    # Source ISO mounted; copy the contents to the build directory, then dismount the ISO
                    [Boolean] $Copied = $this.CopyISO((Join-Path -Path $this.mountDrive -ChildPath "*"),$CustomISOBuildDir)
                    [Boolean] $Dismounted = $this.DismountISO($SourceISOPath)
                    # Determine if the contents were copied and the ISO dismounted
                    If ($Copied -eq $true -And $Dismounted -eq $true) {
                        # Move the install WIM
                        If ($this.MoveWIM((Join-Path -Path $CustomISOBuildDir -ChildPath "sources\install.wim"),$CustomWIMDir) -eq $true) {
                            # Moved WIM; export the desired Index back to the build directory
                            If ($this.ExportImage((Join-Path -Path $CustomWIMDir -ChildPath "install.wim"),$SourceIndex,(Join-Path -Path $CustomISOBuildDir -ChildPath "sources\install.wim")) -eq $true) {
                                # Create the Windows ISO
                                If ($this.CreateISO($CustomISOLabel,$CustomISOBuildDir,$CustomISOOutputPath,$OscdImgExePath) -eq $true) {
                                    # Move the ISO
                                    If ($this.MoveISO($CustomISOOutputPath,$CustomISOMovePath) -eq $true) {
                                        # Moved ISO; report success
                                        $this.Messages.Add("Success")
                                        $this.Succeeded = $true
                                    }
                                }
                            }
                        }
                    }
                }
            } Finally {
                # Determine if the source ISO is still mounted; dismount it
                If ($this.Mounted -eq $true) {
                    $null = $this.DismountISO($SourceISOPath)
                }
            }
        }
    }
    # METHODS: Validate ISO method
    Hidden [Boolean] ValidateISO($CustomISOBuildDir,$CustomISOMovePath,$CustomISOOutputPath,$OscdImgExePath,$SourceISOPath) {
        # Control variable
        [Boolean] $Return = $true
        # Determine if oscdimg.exe is not present
        If ((Test-Path -Path $OscdImgExePath) -eq $false) {
            # Did not find oscdimg.exe; report
            $this.Messages.Add(($OscdImgExePath + " not found. Please see https://onezeroone.dev/active-directory-lab-part-ii-customization-prerequisites/ for more information"))
            $Return = $false
        }
        # Determine if the custom ISO already exists in Downloads directory
        If ((Test-Path -Path $CustomISOMovePath) -eq $true) {
            # Custom ISO exists in the Downloads directory
            $this.Messages.Add(($CustomISOMovePath + " exists"))
            $Return = $false
        }
        # Determine if the custom ISO already exists in the OZO AD Lab directory
        If ((Test-Path -Path $CustomISOOutputPath) -eq $true) {
            # Custom ISO exists in the OZO AD Lab directory
            $this.Messages.Add(($CustomISOOutputPath + " exists"))
            $Return = $false
        }
        # Determine if the source ISO does not exist
        If ((Test-Path -Path $SourceISOPath) -eq $false) {
            # Source ISO does not exist
            $this.Messages.Add(($SourceISOPath + " does not exist"))
            $Return = $false
        }
        # Determine that the build directory exists
        If ((Test-Path -Path $CustomISOBuildDir) -eq $false) {
            $this.Messages.Add(($CustomISOBuildDir + " does not exist"))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: Mount ISO method
    Hidden [Boolean] MountISO($ISOPath) {
        # Control variable
        [Boolean] $Return = $true
        # Try to mount the ISO
        Try {
            Mount-DiskImage -ImagePath $ISOPath -ErrorAction Stop
            # Success; record the mount, so it is undone even if a later step fails, and get the drive letter
            $this.Mounted = $true
            $this.mountDrive = ((Get-DiskImage -ImagePath $ISOPath -ErrorAction Stop | Get-Volume -ErrorAction Stop).DriveLetter + ":")
        } Catch {
            # Failure
            $this.Messages.Add(("Failed to mount " + $ISOPath))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: Copy ISO method
    Hidden [Boolean] CopyISO($SourcePath,$TargetPath) {
        # Control variable
        [Boolean] $Return = $true
        # Try to
        Try {
            Copy-Item -Force -Recurse -Path $SourcePath -Destination $TargetPath -ErrorAction Stop
            # Success
        } Catch {
            # Failure
            $this.Messages.Add("Failed to copy source ISO")
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: Move WIM method
    Hidden [Boolean] MoveWIM($SourcePath,$TargetPath) {
        # Control variable
        [Boolean] $Return = $true
        # Try to move the WIM
        Try {
            Move-Item -Force -LiteralPath $SourcePath -Destination $TargetPath -ErrorAction Stop
            # Success
        } Catch {
            # Failure
            $this.Messages.Add(("Failed to move " + $SourcePath + " to " + $TargetPath))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: Dismount ISO method
    Hidden [Boolean] DismountISO($ISOPath) {
        # Control variable
        [Boolean] $Return = $true
        # Try to dismount the ISO
        Try {
            Dismount-DiskImage -ImagePath $ISOPath -ErrorAction Stop
            # Success; record that the ISO is no longer mounted
            $this.Mounted = $false
        } Catch {
            # Failure
            $this.Messages.Add(("Failed to dismount " + $ISOPath))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: Export Image method
    Hidden [Boolean] ExportImage($ImagePath,$ImageIndex,$ExportedWIMPath) {
        # Control variable
        [Boolean] $Return = $true
        # Determine if the target exists; this run moved the install WIM away, so a file there is not this run's. Export-WindowsImage would append to it, so stop without deleting it
        If ((Test-Path -LiteralPath $ExportedWIMPath) -eq $true) {
            $this.Messages.Add(("Not exporting Index " + $ImageIndex.ToString() + ", because " + $ExportedWIMPath + " already exists and Export-WindowsImage would append to it; remove it and run this script again"))
            return $false
        }
        # Try to export the index
        Try {
            Export-WindowsImage -SourceImagePath $ImagePath -SourceIndex $ImageIndex -DestinationImagePath $ExportedWIMPath -ErrorAction Stop
            # Success;
        } Catch {
            # Failure
            $this.Messages.Add(("Failed to export Index " + $ImageIndex.ToString() + " from " + $ImagePath + " with error " + $_))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: Create Windows ISO method
    Hidden [Boolean] CreateISO($CustomISOLabel,$CustomISOBuildDir,$CustomISOOutputPath,$OscdImgExePath) {
        # Control variable
        [Boolean] $Return = $true
        # Local variables
        [String] $labl = $CustomISOLabel
        [String] $esbp = (Join-Path -Path $CustomISOBuildDir -ChildPath "efi\microsoft\boot\efisys.bin")
        [String] $cibd = $CustomISOBuildDir
        [String] $ciop = $CustomISOOutputPath
        # Try to create the ISO; quote the paths, which may contain spaces
        Try {
            $Process = Start-Process -Wait -NoNewWindow -PassThru -FilePath $OscdimgExePath -ArgumentList ("-u2 -udfver102 -t -l" + $labl + " -b""" + $esbp + """ """ + $cibd + """ """ + $ciop + """") -ErrorAction Stop
            # Determine if oscdimg failed
            If ($Process.ExitCode -ne 0) {
                # oscdimg failed
                $this.Messages.Add(("oscdimg failed with exit code " + $Process.ExitCode + " while creating " + $ciop))
                $Return = $false
            }
        } Catch {
            # Failure
            $this.Messages.Add(("Failed to create the custom ISO with error " + $_))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: Move ISO method
    Hidden [Boolean] MoveISO($CustomISOOutputPath,$CustomISOMovePath) {
        # Control variable
        [Boolean] $Return = $true
        # Try to move the ISO
        Try {
            Move-Item -Path $CustomISOOutputPath -Destination $CustomISOMovePath -ErrorAction Stop
            Unblock-File -Path $CustomISOMovePath -ErrorAction Stop
            # Success
        } Catch {
            # Failure
            $this.Messages.Add(("Failed to move the custom ISO from " + $CustomISOOutputPath + " to " + $CustomISOMovePath))
            $Return = $false
        }
        # Return
        return $Return
    }
}

# MAIN
# Determine if the script was run rather than dot-sourced; the tests dot-source it to load the classes without building anything
If ($MyInvocation.InvocationName -ne ".") {
    # Create a Main object, and exit with 1 if any ISO was not built, or 0 otherwise
    $ozoMain = [Main]::new($OZOADLabDir,$PSBoundParameters.ContainsKey("OZOADLabDir"),$PSCmdlet)
    exit $ozoMain.ExitCode
}
