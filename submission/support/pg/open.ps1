# Start a private, local PostgreSQL instance and run psql, then stop it.
# Run from PowerShell. All experimental calculations live in SQL files.
param(
    [string[]]$Files = @(),
    [switch]$ShowLogin,
    [switch]$Raw,
    [string]$Assignment4 = (Join-Path $PSScriptRoot '..\..\assignment4')
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$private = Join-Path $root 'out\private-postgres'
$cluster = Join-Path $private 'cluster'
$key = Join-Path $private 'local-user.key'
$ready = Join-Path $private 'imported.txt'
$started = $false
$bin = Split-Path -Parent (Get-Command psql.exe).Source
$ctl = Join-Path $bin 'pg_ctl.exe'
$psql = Join-Path $bin 'psql.exe'
$init = Join-Path $bin 'initdb.exe'
$before = @{}
foreach ($n in 'PGPASSWORD','PGCLIENTENCODING','PGOPTIONS','PGSERVICE','PGSSLMODE','PSQL_HISTORY','FILM_A4','FILM_ROOT') {
    $before[$n] = [Environment]::GetEnvironmentVariable($n,'Process')
}
$encodingIn = [Console]::InputEncoding
$encodingOut = [Console]::OutputEncoding
Push-Location -LiteralPath $root
try {
    [Console]::InputEncoding = [System.Text.UTF8Encoding]::new($false)
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $env:PGCLIENTENCODING = 'UTF8'
    $env:PGOPTIONS = '-c jit=off -c timezone=UTC'
    $env:PGSERVICE = $null
    $env:PGSSLMODE = 'disable'
    $env:PSQL_HISTORY = 'NUL'
    $env:FILM_ROOT = $root.Replace('\','/')
    if (!(Test-Path -LiteralPath $private)) {
        New-Item -ItemType Directory -Path $private | Out-Null
    }
    if ((Get-Item -LiteralPath $private).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Unexpected private directory.'}
    if ($Raw) {
        # Windows psql may not open an archive inside a non-ASCII path.
        $a4 = (Resolve-Path -LiteralPath $Assignment4).Path
        $archive = Get-ChildItem -LiteralPath $a4 -Filter 'movie_plots_sql.csv' -File -Recurse |
            Where-Object { (Get-FileHash -LiteralPath $_.FullName).Hash -eq '3d2ea68a1a3ac5c2c108b43d2f0a8c301af0e430bde3cee9e9e6c01706d4badf' } |
            Select-Object -First 1
        if (!$archive) {throw 'Missing original Assignment 4 movie_plots_sql.csv.'}
        Copy-Item -LiteralPath $archive.FullName -Destination $private -Force
        Copy-Item -LiteralPath (Join-Path $a4 'kaggle_plots.csv') -Destination $private -Force
    }
    if (!(Test-Path -LiteralPath $ready)) {
        $a4 = (Resolve-Path -LiteralPath $Assignment4).Path
        $vectors = Join-Path $a4 'movie_vectors_mpnet768.csv'
        $zip = Join-Path $root 'study\ml-latest-small.zip'
        if ((Get-FileHash -LiteralPath $vectors).Hash -ne '199fc2bdf8e9a62a210829b20bfc1b2fead231341203dc971dc9997657d19f7a') {throw 'Use the original Assignment 4 vector CSV.'}
        if ((Get-FileHash -LiteralPath $zip).Hash -ne '696d65a3dfceac7c45750ad32df2c259311949efec81f0f144fdfb91ebc9e436') {throw 'Unexpected MovieLens zip.'}
        Expand-Archive -LiteralPath $zip -DestinationPath $private -Force
        $env:FILM_A4 = $a4.Replace('\','/')
    }
    if (!(Test-Path -LiteralPath $key)) {
        if (Test-Path -LiteralPath $cluster) {throw 'No local key for this cluster. Start a new run.'}
        $env:PGPASSWORD = [Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N')
        $secret = ConvertTo-SecureString -String $env:PGPASSWORD -AsPlainText -Force
        $passwordFile = Join-Path $private ([Guid]::NewGuid().ToString('N') + '.tmp')
        try {
            [IO.File]::WriteAllText($passwordFile,$env:PGPASSWORD + [Environment]::NewLine,[Text.Encoding]::ASCII)
            & $init -D $cluster -U film_lab -A scram-sha-256 -E UTF8 --locale=C --pwfile=$passwordFile | Out-Null
            if ($LASTEXITCODE) {throw 'initdb failed.'}
        } finally {
            if (Test-Path -LiteralPath $passwordFile) {Remove-Item -LiteralPath $passwordFile}
        }
        ConvertFrom-SecureString -SecureString $secret | Set-Content -LiteralPath $key -Encoding ASCII
    } else {
        $secret = ConvertTo-SecureString -String (Get-Content -LiteralPath $key -Raw).Trim()
        $env:PGPASSWORD = [System.Net.NetworkCredential]::new('', $secret).Password
    }
    if (!(Test-Path -LiteralPath (Join-Path $cluster 'PG_VERSION'))) {throw 'Missing private cluster. Use a new run.'}
    if ((Get-Item -LiteralPath $cluster).Attributes -band [IO.FileAttributes]::ReparsePoint) {throw 'Unexpected cluster directory.'}
    if (Test-Path -LiteralPath (Join-Path $cluster 'postmaster.pid')) {
        & $ctl -D $cluster status
        if ($LASTEXITCODE -ne 3) {throw 'This run may still be open. Use its existing window.'}
    }
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $listener.Start()
    $port = $listener.LocalEndpoint.Port
    $listener.Stop()
    $pglog = Join-Path $private 'server.log'
    $startArgs = @('-w','-D',('"' + $cluster + '"'),'-l',('"' + $pglog + '"'),'-o',('"-h 127.0.0.1 -p ' + $port + ' -c shared_buffers=256MB -c jit=off"'),'start')
    $starter = Start-Process -FilePath $ctl -WindowStyle Hidden -PassThru -ArgumentList $startArgs
    $starter.WaitForExit()
    if ($starter.ExitCode -ne 0) { throw "Cannot start private database. See $pglog" }
    $started = $true
    [void][System.IO.Directory]::CreateDirectory((Join-Path $root 'logs'))
    $transcript = Join-Path $root ('logs\sql-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.txt')
    $options = @('-X','-w','-h','127.0.0.1','-p',"$port",'-U','film_lab','-d','postgres','-P','pager=off','-L',$transcript)
    Write-Host "psql log: $transcript"
    if (!(Test-Path -LiteralPath $ready)) {
        & $psql @options -q -v ON_ERROR_STOP=1 -f pg/00_import.psql
        if ($LASTEXITCODE) {throw 'Import failed. No experiment was started.'}
        Set-Content -LiteralPath $ready -Value (Get-Date -Format o) -Encoding ASCII
    }
    if ($Files.Count -gt 0) {
        foreach ($file in $Files) {
            Write-Host "Running $file"
            & $psql @options -v ON_ERROR_STOP=1 -f $file
            if ($LASTEXITCODE) {throw "SQL failed in $file"}
        }
    } else {
        if ($ShowLogin) {
            Write-Host "DataGrip: 127.0.0.1  port=$port  database=postgres  user=film_lab"
            Write-Host "Local password (do not share): $env:PGPASSWORD"
        }
        Write-Host 'Start with \i pg/01_audit.sql or SELECT * FROM p2.similar(6208);'
        Write-Host 'Use \q to close. Tables will be kept for the next session.'
        & $psql @options -v ON_ERROR_STOP=1
        if ($LASTEXITCODE) {throw 'psql ended with an error.'}
    }
} finally {
    foreach ($n in $before.Keys) {[Environment]::SetEnvironmentVariable($n,$before[$n],'Process')}
    if ($started) { & $ctl -w -D $cluster -m fast stop }
    Pop-Location
    [Console]::InputEncoding = $encodingIn
    [Console]::OutputEncoding = $encodingOut
}
