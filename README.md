# Xdebug_On_Demand

## Optional VS Code integration (per workspace)

If you want VS Code to auto-toggle your Xdebug mode only for debugging sessions, a typical approach is:

1. Add two shell tasks in `.vscode/tasks.json`:
   - one to run `c:\xampp\apache_debug.ps1` (before debugging starts),
   - one to run `c:\xampp\apache_restart.ps1` (after debugging ends).
2. Reference those tasks from your PHP debug configuration in `.vscode/launch.json` using:
   - `preLaunchTask`
   - `postDebugTask`

### Example `.vscode/tasks.json`

```json
{
  "version": "2.0.0",
  "tasks": [
    {
      "label": "xampp:enable-debug",
      "type": "shell",
      "command": "powershell",
      "args": [
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        "c:\\\\xampp\\\\apache_debug.ps1"
      ],
      "problemMatcher": []
    },
    {
      "label": "xampp:disable-debug",
      "type": "shell",
      "command": "powershell",
      "args": [
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        "c:\\\\xampp\\\\apache_restart.ps1"
      ],
      "problemMatcher": []
    }
  ]
}
```

### Example `.vscode/launch.json` (PHP Listen)

```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "Listen for Xdebug",
      "type": "php",
      "request": "launch",
      "port": 9003,
      "preLaunchTask": "xampp:enable-debug",
      "postDebugTask": "xampp:disable-debug"
    }
  ]
}
```

### Why this is useful

- Keeps Xdebug off for normal browsing and enabled only while VS Code debug is active.
- Avoids manual switching for each debug session.
- Works workspace-by-workspace, so you can test safely before applying elsewhere.

### Test sequence

1. Run `apache_mode_status.ps1` and confirm current mode/state.
2. Start debug session from VS Code and verify `preLaunchTask` switched mode to debug.
3. Stop debug session and verify `postDebugTask` switched mode back to normal.
