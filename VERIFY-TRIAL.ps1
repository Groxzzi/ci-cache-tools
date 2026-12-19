<#
.SYNOPSIS
    Verifikasi snapshot hasil trial build (run publik + draft staging).
.DESCRIPTION
    Script SNAPSHOT saja: cek status gh auth, tampilkan 5 run terakhir repo
    build, cari draft staging yang cocok pola tag, unduh draft terbaru, lalu
    verifikasi tiap file .sha256 terhadap file hasil unduhan.
    Tanpa loop pemantauan panjang, tanpa mengubah release apa pun, dan tanpa
    memicu workflow dari sini. Trial workflow-nya dijalankan manual dari
    tab Actions repo build oleh owner.
.PARAMETER RepoSlug
    Repo build publik, format akun/repo (WAJIB). Contoh: akunbaru/ci-cache-tools
.PARAMETER TagPattern
    Pola tag draft staging yang dicari. Default: staging-win-core-2.5.8*
.PARAMETER DownloadDir
    Folder tujuan unduhan draft. Default: E:\opencode-build-repo\trial-download
.EXAMPLE
    .\VERIFY-TRIAL.ps1 -RepoSlug akunbaru/ci-cache-tools
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$RepoSlug,
    [string]$TagPattern = 'staging-win-core-2.5.8*',
    [string]$DownloadDir = 'E:\opencode-build-repo\trial-download'
)

# Baris pertama fungsional: matikan proxy env shell (env shell mati di mesin ini).
$env:HTTP_PROXY=""; $env:HTTPS_PROXY=""

$ErrorActionPreference = 'Continue'

Write-Host "=== VERIFY-TRIAL (snapshot) ==="
Write-Host "Repo build  : $RepoSlug"
Write-Host "Pola tag    : $TagPattern"
Write-Host "Folder unduh: $DownloadDir"
Write-Host ""

# ---------------------------------------------------------------------------
# 1. Status login gh (dilaporkan apa adanya, lalu lanjut)
# ---------------------------------------------------------------------------
Write-Host "--- 1. gh auth status ---"
$authOut = gh auth status 2>&1
$authCode = $LASTEXITCODE
if ($authOut) { $authOut | ForEach-Object { Write-Host ("  " + $_) } }
if ($authCode -ne 0) {
    Write-Host "  (gh auth status selesai dengan kode $authCode — lanjut apa adanya)"
}
Write-Host ""

# ---------------------------------------------------------------------------
# 2. Snapshot run terakhir di repo build
# ---------------------------------------------------------------------------
Write-Host "--- 2. Run terakhir di $RepoSlug (maks 5) ---"
$runJson = gh run list -R $RepoSlug --limit 5 --json databaseId,workflowName,status,conclusion,createdAt,headBranch 2>&1
$runCode = $LASTEXITCODE
$runs = @()
if ($runCode -eq 0 -and $runJson) {
    $parsedRuns = ($runJson | Out-String).Trim() | ConvertFrom-Json
    if ($null -ne $parsedRuns) { $runs = @($parsedRuns) }
}
if ($runs.Count -eq 0) {
    Write-Host "belum ada run — jalankan trial dari tab Actions"
    if ($runCode -ne 0 -and $runJson) {
        Write-Host "  (error gh: $runJson)"
    }
} else {
    $runs | Format-Table -AutoSize | Out-String | Write-Host
}
Write-Host ""

# ---------------------------------------------------------------------------
# 3. Cari draft staging di Groxzzl/opencode-r-releases
# ---------------------------------------------------------------------------
Write-Host "--- 3. Draft staging di Groxzzl/opencode-r-releases ---"
$relJson = gh release list -R Groxzzl/opencode-r-releases --limit 30 --json tagName,isDraft,createdAt 2>&1
$relCode = $LASTEXITCODE
$allReleases = @()
if ($relCode -eq 0 -and $relJson) {
    $parsedRels = ($relJson | Out-String).Trim() | ConvertFrom-Json
    if ($null -ne $parsedRels) { $allReleases = @($parsedRels) }
}

$drafts = @($allReleases | Where-Object { $_.isDraft -eq $true -and $_.tagName -like $TagPattern } |
    Sort-Object -Property createdAt -Descending)

if ($drafts.Count -eq 0) {
    Write-Host "Tidak ditemukan draft staging yang cocok dengan pola '$TagPattern'."
    Write-Host "Troubleshooting singkat:"
    Write-Host "  - Cek secret SOURCE_PAT dan RELEASE_PAT sudah terisi di repo build (Settings > Secrets and variables > Actions)."
    Write-Host "  - Cek log run terakhir di tab Actions repo build: apakah run gagal di checkout source, create draft, atau upload aset."
    Write-Host "  - Pastikan tag draft benar-benar mengikuti pola '$TagPattern'."
    if ($relCode -ne 0 -and $relJson) { Write-Host "  (error gh: $relJson)" }
    exit 0
}

Write-Host "Draft ditemukan ($($drafts.Count)):"
$drafts | Format-Table -AutoSize | Out-String | Write-Host

# Bila lebih dari satu draft cocok, ambil yang paling baru (createdAt terbesar).
$tag = $drafts[0].tagName
Write-Host "Draft yang akan diunduh (paling baru): $tag"
Write-Host ""

# ---------------------------------------------------------------------------
# 4. Unduh draft lalu verifikasi checksum .sha256
# ---------------------------------------------------------------------------
Write-Host "--- 4. Unduh draft $tag ---"
New-Item -ItemType Directory -Force -Path $DownloadDir | Out-Null
$dlOut = gh release download $tag -R Groxzzl/opencode-r-releases -D $DownloadDir 2>&1
$dlCode = $LASTEXITCODE
if ($dlCode -ne 0) {
    Write-Host "Unduhan draft gagal (kode $dlCode). Output gh apa adanya:"
    if ($dlOut) { $dlOut | ForEach-Object { Write-Host ("  " + $_) } }
    Write-Host "(butuh gh auth akun dengan push access ke Groxzzl/opencode-r-releases)"
    exit 0
}
if ($dlOut) { $dlOut | ForEach-Object { Write-Host ("  " + $_) } }
Write-Host "Unduhan selesai ke $DownloadDir"
Write-Host ""

Write-Host "--- 5. Verifikasi checksum .sha256 ---"
$shaFiles = @(Get-ChildItem -LiteralPath $DownloadDir -Filter *.sha256 -File -ErrorAction SilentlyContinue)
if ($shaFiles.Count -eq 0) {
    Write-Host "Tidak ada file .sha256 di folder unduhan — tidak ada yang bisa diverifikasi."
    exit 0
}

$total = 0
$pass = 0
$fail = 0

foreach ($shaFile in $shaFiles) {
    Write-Host "Memeriksa $($shaFile.Name):"
    $lines = @(Get-Content -LiteralPath $shaFile.FullName)
    $parsedAny = $false
    foreach ($line in $lines) {
        $t = ("$line").Trim()
        if (-not $t) { continue }
        # Bentuk baris: <hash>  <nama> (termasuk bentuk satu-baris <hash>  <nama>.exe ala build windows)
        if ($t -match '^([0-9a-fA-F]{64})\s+(.+)$') {
            $parsedAny = $true
            $expected = $Matches[1].ToLower()
            $targetName = $Matches[2].Trim().TrimStart('*').Trim()
            $targetName = Split-Path $targetName -Leaf
            $targetPath = Join-Path $DownloadDir $targetName
            $total++
            if (-not (Test-Path -LiteralPath $targetPath)) {
                $fail++
                Write-Host "  FAIL  $targetName (file tidak ditemukan di folder unduhan)"
                continue
            }
            $actual = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash.ToLower()
            if ($actual -eq $expected) {
                $pass++
                Write-Host "  PASS  $targetName"
            } else {
                $fail++
                Write-Host "  FAIL  $targetName"
                Write-Host "        diharapkan: $expected"
                Write-Host "        aktual    : $actual"
            }
        } else {
            Write-Host "  LEWATI baris tidak dikenali di $($shaFile.Name): $t"
        }
    }
    if (-not $parsedAny) {
        Write-Host "  (tidak ada baris <hash>  <nama> yang bisa diparse di file ini)"
    }
}

Write-Host ""
Write-Host "=== Ringkasan checksum ==="
Write-Host "Diperiksa: $total file | PASS: $pass | FAIL: $fail"
if ($fail -eq 0 -and $total -gt 0) {
    Write-Host "Hasil: SEMUA PASS"
} elseif ($total -eq 0) {
    Write-Host "Hasil: tidak ada checksum yang terverifikasi"
} else {
    Write-Host "Hasil: ADA FAIL — jangan pakai hasil build ini sebelum dicek ulang"
}
