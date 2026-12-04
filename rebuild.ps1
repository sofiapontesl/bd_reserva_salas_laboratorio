# rebuild.ps1
# Recria o banco "reservas" do zero e roda todos os scripts de sql\ em ordem.
# Prova que o projeto é reproduzível: banco vazio + scripts = sistema completo.
# Uso (no PowerShell, dentro de C:\Projects\bd):   .\rebuild.ps1
# A senha do usuário postgres é lida automaticamente de %APPDATA%\postgresql\pgpass.conf

$Banco   = 'reservas'   # nome do banco do projeto
$Usuario = 'postgres'   # superusuário criado na instalação

# Os .sql são salvos em UTF-8. Sem isso, o psql no Windows lê os acentos errado.
$env:PGCLIENTENCODING = 'UTF8'
# Esconde avisos informativos (NOTICE) e mostra só avisos e erros, para a saída ficar limpa.
$env:PGOPTIONS = '-c client_min_messages=warning'

# 1) Apaga o banco antigo (se existir) e cria um novo, vazio.
#    Conectamos no banco administrativo "postgres", porque não dá para apagar o banco em que se está conectado.
#    WITH (FORCE) derruba conexões abertas (ex.: um pgAdmin esquecido aberto).
Write-Host "==> Recriando o banco '$Banco'..."
psql -U $Usuario -d postgres -v ON_ERROR_STOP=1 -q -c "DROP DATABASE IF EXISTS $Banco WITH (FORCE);"
if ($LASTEXITCODE -ne 0) { Write-Host 'Falha ao apagar o banco.' -ForegroundColor Red; exit 1 }
psql -U $Usuario -d postgres -v ON_ERROR_STOP=1 -q -c "CREATE DATABASE $Banco ENCODING 'UTF8';"
if ($LASTEXITCODE -ne 0) { Write-Host 'Falha ao criar o banco.' -ForegroundColor Red; exit 1 }

# 2) Roda cada arquivo .sql em ordem alfabética (por isso os prefixos 01_, 02_, ...).
#    ON_ERROR_STOP=1: no primeiro erro de SQL o psql para e devolve código diferente de 0.
#    Assim um erro no 03_ não passa despercebido enquanto o 04_ roda "por cima".
$scripts = @(Get-ChildItem -Path "$PSScriptRoot\sql" -Filter '*.sql' | Sort-Object Name)
foreach ($s in $scripts) {
    Write-Host "==> Rodando $($s.Name)"
    psql -U $Usuario -d $Banco -v ON_ERROR_STOP=1 -q -f $s.FullName
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Erro em $($s.Name). Rebuild interrompido." -ForegroundColor Red
        exit 1
    }
}

Write-Host "Banco '$Banco' recriado com sucesso ($($scripts.Count) scripts)." -ForegroundColor Green
