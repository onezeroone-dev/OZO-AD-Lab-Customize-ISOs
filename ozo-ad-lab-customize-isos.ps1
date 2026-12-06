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
    Builds the two custom installer ISOs for the One Zero One Active Directory lab.
    .DESCRIPTION
    The ozo-ad-lab-customize-isos script builds OZO-AD-Lab-Client.iso and OZO-AD-Lab-Server.iso from the Windows evaluation ISOs and the OZO Lab release in the lab folder, and saves them in your Downloads folder. It is the customization operator's last step: hand the two ISOs to whoever installs the lab, who runs ozo-lab-implement-prerequisites -Installation and then ozo-lab-create-vms -AD. The ISOs contain Microsoft's evaluation software, so hand them only to people building the lab for the same organisation as you, and don't publish them.

    Run ozo-lab-implement-prerequisites -Customization first; it installs the Windows ADK Deployment Tools, extracts the OZO Lab release to C:\ozo-lab and downloads the evaluation ISOs into its ISO folder.

    For each ISO, the script mounts the evaluation ISO, copies its contents into the build folder beside the lab's answer file and build scripts, keeps only the Windows edition the lab uses (index 1 of the client evaluation ISO, index 2 of the server evaluation ISO), and creates the ISO with oscdimg. The evaluation ISO is always dismounted, even after a failure. An ISO that already exists in your Downloads folder or the lab's ISO folder is reported as skipped and isn't built again; one in your Downloads folder is unblocked first, and if that fails, the failure is reported instead. An ISO is not built if its evaluation ISO or build folder is missing, or if oscdimg.exe isn't installed.

    The script writes its messages through OZOLogger. It exits with 0 when every ISO it was asked to build was built or was skipped because it already existed, and 1 otherwise.
    .PARAMETER OZOADLabDir
    Specifies the lab folder that ozo-lab-implement-prerequisites -Customization creates. The alias is OZOLabDir. If you don't give it, the script uses $Env:SystemDrive\ozo-lab, or $Env:SystemDrive\ozo-ad-lab from earlier versions if only that folder exists. A folder you give is used exactly, without that fallback.
    .PARAMETER WhatIf
    Shows which ISOs the script would build, without building anything.
    .PARAMETER Confirm
    Prompts you for confirmation before building each ISO.
    .EXAMPLE
    ozo-ad-lab-customize-isos
    Builds both custom ISOs from the lab folder C:\ozo-lab, and saves them in your Downloads folder.
    .EXAMPLE
    ozo-ad-lab-customize-isos -OZOADLabDir "D:\ozo-lab"
    Builds both custom ISOs from the lab folder D:\ozo-lab.
    .EXAMPLE
    ozo-ad-lab-customize-isos -WhatIf
    Shows which ISOs the script would build, without building anything.
    .INPUTS
    None. You can't pipe objects to this script.
    .OUTPUTS
    None. The script writes its results through OZOLogger, and its exit code is 0 or 1.
    .LINK
    https://github.com/onezeroone-dev/OZO-AD-Lab-Customize-ISOs/blob/main/README.md
    .LINK
    https://onezeroone.dev/ozo-lab-part-ii-customize-the-installer-isos/
    .NOTES
    Run this script in an Administrator PowerShell session (Windows PowerShell 5.1 or PowerShell 7). It requires the OZOLogger 1.1.0 module and the Windows ADK Deployment Tools. The ISOs it builds contain Microsoft evaluation software, so Microsoft's licence terms for that software apply to them; don't publish them.

    Copyright (C) 2025-2026 Andy Lievertz. SPDX-License-Identifier: GPL-2.0-only. This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License version 2 as published by the Free Software Foundation. It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See https://www.gnu.org/licenses/old-licenses/gpl-2.0.html for details.
#>

# Parameters
[CmdletBinding(SupportsShouldProcess = $true)] Param(
    [Parameter(Mandatory=$false,HelpMessage="Specifies the lab folder that ozo-lab-implement-prerequisites -Customization creates.")][Alias("OZOLabDir")][String]$OZOADLabDir = (Join-Path -Path $Env:SystemDrive -ChildPath "ozo-lab")
)

# CLASSES
# Main class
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
        # Create a logger object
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
            # ShouldProcess confirms; build the client ISO from the label, build folder, Downloads path, mount folder, output path, WIM folder, source index and source ISO
            $this.ozoISOs.Add(([OzoISO]::new(
                "OZO-AD-Lab-Client",
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "Builds\Client"),
                (Join-Path -Path $this.downloadsDirectory -ChildPath "OZO-AD-Lab-Client.iso"),
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "Mount"),
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "ISO\OZO-AD-Lab-Client.iso"),
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "WIM\Windows Client"),
                1,
                (Join-Path -Path $this.ozoADLabDirectory -ChildPath "ISO\microsoft-windows-client-evaluation.iso")
            )))
        } Else {
            # ShouldProcess does not confirm; log it
            $this.ozoLogger.Write("OZO-AD-Lab-Client results: not built, because -WhatIf was used or the confirmation was declined.","Information")
        }
        # Determine if ShouldProcess confirms building the server ISO
        If ($Cmdlet.ShouldProcess("OZO-AD-Lab-Server.iso","Build custom ISO")) {
            # ShouldProcess confirms; build the server ISO from the label, build folder, Downloads path, mount folder, output path, WIM folder, source index and source ISO
            $this.ozoISOs.Add(([OzoISO]::new(
                "OZO-AD-Lab-Server",
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "Builds\Server"),
                (Join-Path -Path $this.downloadsDirectory -ChildPath "OZO-AD-Lab-Server.iso"),
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "Mount"),
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "ISO\OZO-AD-Lab-Server.iso"),
                (Join-Path -Path $this.ozoADLabDirectory  -ChildPath "WIM\Windows Server"),
                2,
                (Join-Path -Path $this.ozoADLabDirectory -ChildPath "ISO\microsoft-windows-server-evaluation.iso")
            )))
        } Else {
            # ShouldProcess does not confirm; log it
            $this.ozoLogger.Write("OZO-AD-Lab-Server results: not built, because -WhatIf was used or the confirmation was declined.","Information")
        }
        # Iterate over the ISOs; log each one's results and set the exit code
        ForEach ($ozoISO in $this.ozoISOs) {
            # Log the results for the current ISO
            $this.ozoLogger.Write(($ozoISO.CustomIsoLabel + " results: " + ($ozoISO.Messages -Join(";"))),"Information")
            # Determine if the ISO was neither built nor skipped because it already exists
            If ($ozoISO.Succeeded -eq $false -And $ozoISO.Skipped -eq $false) {
                # ISO was not built; set the exit code to 1
                $this.ExitCode = 1
            }
        }
        # Log a process end message
        $this.ozoLogger.Write("Process complete.","Information")
    }
    # METHODS: ResolveLabDir static method
    static [String] ResolveLabDir([Boolean]$Bound,[String]$Requested,[String]$DefaultDir,[String]$LegacyDir) {
        # Determine if the folder was given, or the requested folder exists; use it
        If ($Bound -eq $true -Or (Test-Path -LiteralPath $Requested -PathType Container) -eq $true) {
            # Folder was given or exists; return it
            return $Requested
        }
        # Determine if the requested folder is the default and only the earlier folder exists; use the earlier folder
        If ($Requested -eq $DefaultDir -And (Test-Path -LiteralPath $LegacyDir -PathType Container) -eq $true) {
            # Only the earlier folder exists; return it
            return $LegacyDir
        }
        # Neither exists; return the requested folder, so validation reports it
        return $Requested
    }
}

# OzoISO class
Class OzoISO {
    # PROPERTIES: Booleans
    [Boolean] $Mounted = $false
    [Boolean] $Proceed = $true
    [Boolean] $Skipped = $false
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
        # Set the oscdimg.exe path
        [String] $OscdImgExePath = (Join-Path -Path ${Env:ProgramFiles(x86)} -ChildPath "Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe")
        # Iterate over the places a custom ISO from an earlier run can be: the Downloads folder and the lab's ISO folder
        ForEach ($ExistingPath in @($CustomISOMovePath,$CustomISOOutputPath)) {
            # Determine if the custom ISO already exists there
            If ((Test-Path -LiteralPath $ExistingPath) -eq $true) {
                # Custom ISO exists; determine if it is in the Downloads folder and fails to unblock, since unblocking it again is harmless
                If ($ExistingPath -eq $CustomISOMovePath -And $this.UnblockISO($ExistingPath,"which already exists from an earlier run","run {0}, or move or delete it and run this script again") -eq $false) {
                    # Custom ISO failed to unblock; return without recording it as skipped, so the run exits with 1
                    return
                }
                # Custom ISO exists and any copy in Downloads is unblocked; record it as skipped and return, so a rerun isn't a failure
                $this.Messages.Add(("Skipped, because " + $ExistingPath + " already exists; to build it again, move or delete it from your Downloads folder and from the lab's ISO folder"))
                $this.Skipped = $true
                return
            }
        }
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
                        # Contents copied and ISO dismounted; determine if the install WIM moves to the WIM folder
                        If ($this.MoveWIM((Join-Path -Path $CustomISOBuildDir -ChildPath "sources\install.wim"),$CustomWIMDir) -eq $true) {
                            # Install WIM moved; determine if the chosen index exports back to the build folder
                            If ($this.ExportImage((Join-Path -Path $CustomWIMDir -ChildPath "install.wim"),$SourceIndex,(Join-Path -Path $CustomISOBuildDir -ChildPath "sources\install.wim")) -eq $true) {
                                # Index exported; determine if the ISO is created
                                If ($this.CreateISO($CustomISOLabel,$CustomISOBuildDir,$CustomISOOutputPath,$OscdImgExePath) -eq $true) {
                                    # ISO created; determine if it moves to the Downloads folder
                                    If ($this.MoveISO($CustomISOOutputPath,$CustomISOMovePath) -eq $true) {
                                        # ISO moved; report success
                                        $this.Messages.Add("Success")
                                        $this.Succeeded = $true
                                    }
                                }
                            }
                        }
                    }
                }
                # Success
            } Finally {
                # Determine if the source ISO is still mounted
                If ($this.Mounted -eq $true) {
                    # Source ISO is still mounted; dismount it
                    $null = $this.DismountISO($SourceISOPath)
                }
            }
        }
    }
    # METHODS: ValidateISO method
    Hidden [Boolean] ValidateISO($CustomISOBuildDir,$CustomISOMovePath,$CustomISOOutputPath,$OscdImgExePath,$SourceISOPath) {
        # Control variable
        [Boolean] $Return = $true
        # Determine if oscdimg.exe is not present
        If ((Test-Path -LiteralPath $OscdImgExePath) -eq $false) {
            # oscdimg.exe not found; record it
            $this.Messages.Add(($OscdImgExePath + " not found. Please see https://onezeroone.dev/ozo-lab-part-ii-customization-prerequisites/ for more information"))
            $Return = $false
        }
        # Determine if the source ISO does not exist
        If ((Test-Path -LiteralPath $SourceISOPath) -eq $false) {
            # Source ISO does not exist; record it
            $this.Messages.Add(($SourceISOPath + " does not exist"))
            $Return = $false
        }
        # Determine if the build folder does not exist
        If ((Test-Path -LiteralPath $CustomISOBuildDir) -eq $false) {
            # Build folder does not exist; record it
            $this.Messages.Add(($CustomISOBuildDir + " does not exist"))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: MountISO method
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
            # Failure; record it
            $this.Messages.Add(("Failed to mount " + $ISOPath))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: CopyISO method
    Hidden [Boolean] CopyISO($SourcePath,$TargetPath) {
        # Control variable
        [Boolean] $Return = $true
        # Try to copy the source ISO's contents to the build folder
        Try {
            Copy-Item -Force -Recurse -Path $SourcePath -Destination $TargetPath -ErrorAction Stop
            # Success
        } Catch {
            # Failure; record it
            $this.Messages.Add("Failed to copy source ISO")
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: MoveWIM method
    Hidden [Boolean] MoveWIM($SourcePath,$TargetPath) {
        # Control variable
        [Boolean] $Return = $true
        # Try to move the WIM
        Try {
            Move-Item -Force -LiteralPath $SourcePath -Destination $TargetPath -ErrorAction Stop
            # Success
        } Catch {
            # Failure; record it
            $this.Messages.Add(("Failed to move " + $SourcePath + " to " + $TargetPath))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: DismountISO method
    Hidden [Boolean] DismountISO($ISOPath) {
        # Control variable
        [Boolean] $Return = $true
        # Try to dismount the ISO
        Try {
            Dismount-DiskImage -ImagePath $ISOPath -ErrorAction Stop
            # Success; record that the ISO is no longer mounted
            $this.Mounted = $false
        } Catch {
            # Failure; record it
            $this.Messages.Add(("Failed to dismount " + $ISOPath))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: ExportImage method
    Hidden [Boolean] ExportImage($ImagePath,$ImageIndex,$ExportedWIMPath) {
        # Control variable
        [Boolean] $Return = $true
        # Determine if the target WIM exists; this run moved the install WIM away, so a file there isn't this run's
        If ((Test-Path -LiteralPath $ExportedWIMPath) -eq $true) {
            # Target exists; Export-WindowsImage would append to it, so record it and return false without deleting it
            $this.Messages.Add(("Not exporting Index " + $ImageIndex.ToString() + ", because " + $ExportedWIMPath + " already exists and Export-WindowsImage would append to it; remove it and run this script again"))
            return $false
        }
        # Try to export the index
        Try {
            Export-WindowsImage -SourceImagePath $ImagePath -SourceIndex $ImageIndex -DestinationImagePath $ExportedWIMPath -ErrorAction Stop
            # Success
        } Catch {
            # Failure; record it
            $this.Messages.Add(("Failed to export Index " + $ImageIndex.ToString() + " from " + $ImagePath + " with error " + $_))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: CreateISO method
    Hidden [Boolean] CreateISO($CustomISOLabel,$CustomISOBuildDir,$CustomISOOutputPath,$OscdImgExePath) {
        # Control variable
        [Boolean] $Return = $true
        # Set the oscdimg arguments: the label, the UEFI boot file, the build folder and the output path
        [String] $labl = $CustomISOLabel
        [String] $esbp = (Join-Path -Path $CustomISOBuildDir -ChildPath "efi\microsoft\boot\efisys.bin")
        [String] $cibd = $CustomISOBuildDir
        [String] $ciop = $CustomISOOutputPath
        # Try to create the ISO; quote the paths, which may contain spaces
        Try {
            $Process = Start-Process -Wait -NoNewWindow -PassThru -FilePath $OscdimgExePath -ArgumentList ("-u2 -udfver102 -t -l" + $labl + " -b""" + $esbp + """ """ + $cibd + """ """ + $ciop + """") -ErrorAction Stop
            # Determine if oscdimg failed
            If ($Process.ExitCode -ne 0) {
                # oscdimg failed; record the exit code
                $this.Messages.Add(("oscdimg failed with exit code " + $Process.ExitCode + " while creating " + $ciop))
                $Return = $false
            }
            # Success
        } Catch {
            # Failure; record it
            $this.Messages.Add(("Failed to create the custom ISO with error " + $_))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: MoveISO method
    Hidden [Boolean] MoveISO($CustomISOOutputPath,$CustomISOMovePath) {
        # Control variable
        [Boolean] $Return = $true
        # Try to move the ISO to the Downloads folder
        Try {
            Move-Item -LiteralPath $CustomISOOutputPath -Destination $CustomISOMovePath -ErrorAction Stop
            # Success; unblock it and return the result, since UnblockISO records its own failure
            $Return = $this.UnblockISO($CustomISOMovePath,"after moving it to your Downloads folder","run this script again to unblock it, or run {0}")
        } Catch {
            # Failure; record it
            $this.Messages.Add(("Failed to move the custom ISO from " + $CustomISOOutputPath + " to " + $CustomISOMovePath + " with error " + $_))
            $Return = $false
        }
        # Return
        return $Return
    }
    # METHODS: UnblockISO method
    Hidden [Boolean] UnblockISO($ISOPath,$Context,$Remedy) {
        # Control variable
        [Boolean] $Return = $true
        # Try to unblock the ISO
        Try {
            Unblock-File -LiteralPath $ISOPath -ErrorAction Stop
            # Success
        } Catch {
            # Failure; record it with the context and the remedy, whose {0} becomes the exact Unblock-File command, with any single quote in the path doubled
            [String] $Command = ("Unblock-File -LiteralPath '" + $ISOPath.Replace("'","''") + "'")
            $this.Messages.Add(("Failed to unblock " + $ISOPath + ", " + $Context + ", with error " + $_ + "; " + ($Remedy -f $Command)))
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
