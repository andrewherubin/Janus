' Janus hidden launcher.
' Usage: wscript.exe //B //Nologo launch-hidden.vbs <program> [arguments...]
' Starts the program with a hidden window and returns immediately.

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

Dim args, command, index, shell, exitCode
Set args = WScript.Arguments
If args.Count < 1 Then
    WScript.Quit 2
End If
command = QuoteArg(args(0))
For index = 1 To args.Count - 1
    command = command & " " & QuoteArg(args(index))
Next
exitCode = 0
On Error Resume Next
Set shell = CreateObject("WScript.Shell")
If Err.Number <> 0 Then
    WScript.Quit 3
End If
shell.Run command, 0, False
If Err.Number <> 0 Then
    exitCode = 4
End If
WScript.Quit exitCode
