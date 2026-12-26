' Janus windowless launcher.
' Starts launch.ps1 in a hidden PowerShell process in detached mode, taking
' care to pass arguments with spaces/non-ASCII intact. No console window is
' left attached to the game process.

Option Explicit

Function QuoteArg(value)
    Dim needsQuotes, i, ch, backslashes, result
    If Len(value) = 0 Then
        QuoteArg = """"""
        Exit Function
    End If
    needsQuotes = False
    If InStr(value, " ") > 0 Or InStr(value, vbTab) > 0 Or InStr(value, """") > 0 Or InStr(value, vbLf) > 0 Or InStr(value, vbCr) > 0 Then
        needsQuotes = True
    End If
    If Not needsQuotes Then
        QuoteArg = value
        Exit Function
    End If
    result = ""
    backslashes = 0
    For i = 1 To Len(value)
        ch = Mid(value, i, 1)
        If ch = "\" Then
            backslashes = backslashes + 1
        ElseIf ch = """" Then
            result = result & String(backslashes * 2 + 1, "\") & """"
            backslashes = 0
        Else
            If backslashes > 0 Then
                result = result & String(backslashes, "\")
                backslashes = 0
            End If
            result = result & ch
        End If
    Next
    If backslashes > 0 Then
        result = result & String(backslashes * 2, "\")
    End If
    QuoteArg = """" & result & """"
End Function

Dim fso, shell, root, scriptPath, command, i
Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")
root = fso.GetParentFolderName(WScript.ScriptFullName)
scriptPath = fso.BuildPath(root, "launch.ps1")
If Not fso.FileExists(scriptPath) Then
    MsgBox "Janus launcher script was not found:" & vbCrLf & scriptPath, vbCritical, "Janus"
    WScript.Quit 2
End If
command = "powershell.exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File " & QuoteArg(scriptPath) & " -Detach"
For i = 0 To WScript.Arguments.Count - 1
    command = command & " " & QuoteArg(WScript.Arguments(i))
Next
shell.Run command, 0, False
WScript.Quit 0
