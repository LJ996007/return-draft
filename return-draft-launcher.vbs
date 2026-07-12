Option Explicit

Dim shell
Dim fileSystem
Dim scriptDirectory
Dim powerShellScriptPath
Dim targetDirectory
Dim command

If WScript.Arguments.Count = 0 Then
    WScript.Quit 1
End If

targetDirectory = WScript.Arguments(0)

Set shell = CreateObject("WScript.Shell")
Set fileSystem = CreateObject("Scripting.FileSystemObject")

scriptDirectory = fileSystem.GetParentFolderName(WScript.ScriptFullName)
powerShellScriptPath = fileSystem.BuildPath(scriptDirectory, "return-draft.ps1")

command = "powershell.exe -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File " _
    & Quote(powerShellScriptPath) _
    & " -TargetDirectory " & Quote(targetDirectory) _
    & " -Silent"

shell.Run command, 0, False

WScript.Quit 0

Private Function Quote(ByVal value)
    Quote = Chr(34) & value & Chr(34)
End Function
