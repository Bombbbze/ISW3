$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    & .\.venv\Scripts\python.exe manage.py migrate --settings=LittlecowApi.settings_local
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo preparar la base local.' }
    & .\.venv\Scripts\python.exe manage.py runserver 127.0.0.1:8000 --settings=LittlecowApi.settings_local --noreload
} finally {
    Pop-Location
}
