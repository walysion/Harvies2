Set-Location "C:\Users\USUARIO\Desktop\programas walter\HARVIESDOS"

# Primero mostramos qué imports tiene App.tsx y LeftCorePanel.tsx para confirmar
Write-Host "--- IMPORTS DE App.tsx ---" -ForegroundColor Cyan
Get-Content "frontend/src/App.tsx" | Select-String "import"

Write-Host "`n--- CONTENIDO DE LeftCorePanel.tsx ---" -ForegroundColor Cyan
Get-Content "frontend/src/components/hud/LeftCorePanel.tsx"