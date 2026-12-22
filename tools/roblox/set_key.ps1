# Enregistre la clé Open Cloud et l'identifiant créateur dans les variables d'environnement
# de l'utilisateur. La clé est saisie masquée et n'est jamais affichée.
# Usage : powershell -ExecutionPolicy Bypass -File tools/roblox/set_key.ps1

$secure = Read-Host "Colle la cle API Open Cloud (rien ne s'affiche)" -AsSecureString
$bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
    $key = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr).Trim()
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
}
$id = (Read-Host "Ton identifiant Roblox (le nombre dans roblox.com/users/<nombre>/profile)").Trim()

if (-not $key) { Write-Host "Cle vide : rien n'est enregistre."; exit 1 }
if ($id -notmatch '^\d+$') { Write-Host "Identifiant invalide (chiffres uniquement) : rien n'est enregistre."; exit 1 }

[Environment]::SetEnvironmentVariable('ROBLOX_API_KEY', $key, 'User')
[Environment]::SetEnvironmentVariable('ROBLOX_CREATOR_ID', $id, 'User')
Write-Host ("OK : cle enregistree ({0} caracteres), identifiant {1}." -f $key.Length, $id)
