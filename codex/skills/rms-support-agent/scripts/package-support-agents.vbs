Option Explicit

Dim fso, shell, scriptDir, exportScript, documentsDir, outputDir
Dim timestamp, outputPath, command, exitCode

Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")

scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
exportScript = fso.BuildPath(scriptDir, "export-support-agents.ps1")

If Not fso.FileExists(exportScript) Then
    MsgBox "Export script not found:" & vbCrLf & exportScript, vbCritical, "Support Agent Export"
    WScript.Quit 1
End If

documentsDir = shell.SpecialFolders("MyDocuments")
outputDir = fso.BuildPath(documentsDir, "Codex\SupportAgentExports")
EnsureFolder outputDir

timestamp = Year(Now) & Pad2(Month(Now)) & Pad2(Day(Now)) & "-" & Pad2(Hour(Now)) & Pad2(Minute(Now)) & Pad2(Second(Now))
outputPath = fso.BuildPath(outputDir, "support-agents-portable-" & timestamp & ".zip")

command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File " & Quote(exportScript) & " -OutputPath " & Quote(outputPath)
exitCode = shell.Run(command, 1, True)

If exitCode = 0 And fso.FileExists(outputPath) Then
    MsgBox "Support agent package created:" & vbCrLf & outputPath, vbInformation, "Support Agent Export"
    shell.Run "explorer.exe /select," & Quote(outputPath), 1, False
Else
    MsgBox "Support agent export failed. Exit code: " & exitCode & vbCrLf & "Output path:" & vbCrLf & outputPath, vbCritical, "Support Agent Export"
End If

Sub EnsureFolder(ByVal folderPath)
    Dim parentPath

    If fso.FolderExists(folderPath) Then
        Exit Sub
    End If

    parentPath = fso.GetParentFolderName(folderPath)
    If Len(parentPath) > 0 And Not fso.FolderExists(parentPath) Then
        EnsureFolder parentPath
    End If

    fso.CreateFolder folderPath
End Sub

Function Quote(ByVal value)
    Quote = Chr(34) & value & Chr(34)
End Function

Function Pad2(ByVal value)
    If Len(CStr(value)) < 2 Then
        Pad2 = "0" & CStr(value)
    Else
        Pad2 = CStr(value)
    End If
End Function
