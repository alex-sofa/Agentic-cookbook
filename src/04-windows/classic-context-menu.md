# Classic context menu in Windows 11

**Problem:** Windows 11 shows a shortened right-click menu and hides most entries behind "Show more options".

**Solution:** Create an empty `InprocServer32` key for the new menu's handler. Explorer then falls back to the classic menu. The change applies to the current user only and needs no admin rights.

## Steps

1. Apply in `cmd`:
   ```
   reg.exe add "HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32" /f /ve
   ```
2. Restart Explorer:
   ```
   taskkill /f /im explorer.exe & start explorer.exe
   ```

**Undo:**
```
reg.exe delete "HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}" /f
taskkill /f /im explorer.exe & start explorer.exe
```

## Notes

- In PowerShell, `&` is not a command separator; use `;`.
- A feature update can reset the setting. Run step 1 again.
- Group policy on managed PCs may block writes under `HKCU\Software\Classes`.
