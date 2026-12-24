#requires -Version 5.1
<#
.SYNOPSIS
  ModArchive Downloaderr - PowerShell port of the bash moddownloaderr script.
.DESCRIPTION
  Downloads modules from modarchive.org. No extra tools needed beyond a
  stock Windows PowerShell (5.1+) or PowerShell 7+ install.
.EXAMPLE
  .\ModDownloaderr.ps1 -Genre 6 -Rating 7,10
.EXAMPLE
  .\ModDownloaderr.ps1 -Section topscore -MaxTracks 20
.EXAMPLE
  .\ModDownloaderr.ps1 -Artist "some+artist"
.EXAMPLE
  .\ModDownloaderr.ps1 -ListGenres
#>

param(
    [switch]$Help,

    [ValidateSet('uploads','new','featured','favourites','downloads','topscore','random')]
    [string]$Section,

    [string]$Artist,
    [string]$Module,
    [int]$Genre,
    [double[]]$Rating,
    [string[]]$Format,
    [int]$MaxTracks = 9999,
    [string]$OutDir,
    [switch]$Shuffle,
    [switch]$ListGenres,
    [switch]$DebugMode
)

$ProgressPreference = 'SilentlyContinue'   # Invoke-WebRequest is much faster without the progress bar
$HasRating = $PSBoundParameters.ContainsKey('Rating')
$RateMin = $null
$RateMax = $null
if ($HasRating) {
    if ($Rating.Count -lt 1 -or $Rating.Count -gt 2) {
        Write-Error "-Rating expects 1 number (exact) or 2 numbers (range), e.g. -Rating 7 or -Rating 2,5"
        exit 1
    }
    if ($Rating.Count -eq 1) {
        $RateMin = $Rating[0]
        $RateMax = $Rating[0]
    } else {
        $RateMin = [Math]::Min($Rating[0], $Rating[1])
        $RateMax = [Math]::Max($Rating[0], $Rating[1])
    }
}

# -Format: accepts it,mptm,xm,mod  (also ".it", "*.IT" or "it mptm" in quotes)
$FormatList = @()
if ($PSBoundParameters.ContainsKey('Format')) {
    $FormatList = @($Format |
        ForEach-Object { $_ -split '[\s,]+' } |
        ForEach-Object { ($_ -replace '[^A-Za-z0-9]', '').ToLower() } |
        Where-Object { $_ } |
        Select-Object -Unique)
    if ($FormatList.Count -eq 0) {
        Write-Error "No valid format given to -Format (example: -Format it,xm,mod)"
        exit 1
    }
}
$HasFormat = $FormatList.Count -gt 0

# ---------------------------------------------------------------------------
# Genre table (same ids as modarchive.org / the original bash script)
# ---------------------------------------------------------------------------
$GenreTable = [ordered]@{
    1="Electronic"; 2="Electronic (Ambient)"; 3="Electronic (Dance)"; 6="Electronic (Drum & Bass)"
    7="Electronic (Techno)"; 8="Video Game"; 9="Electronic (Breakbeat)"; 10="Electronic (House)"
    11="Electronic (Progressive)"; 12="Pop"; 13="Rock"; 14="Rock (Hard)"; 15="Rock (Soft)"
    18="Country"; 19="Blues"; 21="Folk"; 22="Hip-hop"; 24="Ska"; 25="Soul"; 26="R & B"; 27="Reggae"
    28="Medieval"; 29="Jazz"; 30="Jazz (Acid)"; 31="Jazz (Modern)"; 32="Funk"; 34="Electronic (Industrial)"
    35="Punk"; 36="Metal"; 37="Metal (Extreme)"; 38="Gothic"; 39="Electronic (Hardcore)"
    40="Electronic (Gabber)"; 41="Other"; 42="World"; 43="Soundtrack"; 44="New Age"; 45="Comedy"
    46="Experimental"; 47="Spiritual"; 48="Alternative"; 49="Religious"; 50="Orchestral"; 52="Fantasy"
    53="One Hour Compo"; 54="Chiptune"; 55="Demo Style"; 56="Ballad"; 58="Disco"; 59="Piano"
    60="Electronic (Jungle)"; 61="Pop (Synth)"; 62="Pop (Soft)"; 63="Trance (Acid)"; 64="Trance (Hard)"
    65="Electronic (Rave)"; 66="Trance (Goa)"; 67="Trance (Dream)"; 70="Trance (Tribal)"; 71="Trance"
    72="Christmas"; 74="Big Band"; 75="Swing"; 76="Vocal Montage"; 82="Halloween"
    85="Trance (Progressive)"; 99="Electronic (IDM)"; 100="Electronic (Other)"; 101="Electronic (Minimal)"
    102="Fusion"; 103="Grunge"; 105="Bluegrass"; 106="Chillout"; 107="Easy Listening"
}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
function Show-Usage {
@"
ModDownloaderr.ps1 - PowerShell port of moddownloaderr

  -Help                 Show this help
  -MaxTracks <n>        Cap the number of tracks downloaded (default 9999)
  -Section <name>       One of: uploads, new, featured, favourites, downloads, topscore, random
  -Artist <text>        Search the artist database (use + instead of spaces)
  -Module <text>        Search title/filename (use + instead of spaces)
  -Genre <id>           Download a specific genre id (-ListGenres to see them)
  -Rating <n>           Keep only modules rated exactly <n> (0-10).
  -Rating <n>,<m>       Keep only modules rated between <n> and <m>
                        (inclusive, order doesn't matter). Unrated
                        modules are always excluded when -Rating is used.
  -Format <ext,ext,..>  Only download these file extensions, e.g. -Format it,mptm,xm,mod
                        (case-insensitive; ".it" or "*.it" also accepted). Works with
                        every mode and combines with -Rating.
  -OutDir <path>        Where to save files (skips the interactive prompt)
  -Shuffle              Shuffle the download order
  -ListGenres           Print all genre ids and exit
  -DebugMode            Verbose diagnostic output

Examples:
  .\ModDownloaderr.ps1 -Genre 6 -Rating 7,10
  .\ModDownloaderr.ps1 -Section topscore -MaxTracks 20
  .\ModDownloaderr.ps1 -Genre 6 -Rating 7,10 -Format it,xm
"@ | Write-Host
}

function Show-Genres {
    Write-Host "Genre ids:"
    $GenreTable.GetEnumerator() | Sort-Object Name | ForEach-Object {
        "{0,4} : {1}" -f $_.Key, $_.Value | Write-Host
    }
}

function Get-Html {
    param([string]$Url)
    if ($DebugMode) { Write-Host "DEBUG url: $Url" -ForegroundColor DarkGray }
    try {
        $resp = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec 30
        return $resp.Content
    } catch {
        Write-Warning "Failed to fetch $Url : $_"
        return ""
    }
}

function Test-NoResults {
    param([string]$Html)
    return [bool]($Html -match '(?i)no\s+\w*\s*were.found')
}

function Get-PageCount {
    param([string]$Html)
    $m = [regex]::Matches($Html, 'page=(\d+)#mods')
    if ($m.Count -eq 0) { return 1 }
    return ($m | ForEach-Object { [int]$_.Groups[1].Value } | Measure-Object -Maximum).Maximum
}

function Get-AllDownloadLinks {
    param([string]$Html)
    [regex]::Matches($Html, 'https://api\.modarchive\.org/downloads\.php\?moduleid=\d+#[^"''<>]+') |
        ForEach-Object { $_.Value } | Select-Object -Unique
}

# Same idea as the bash filter_by_rating(): split on <tr> blocks so the
# download link and its "Rated X / Y" (or "Unrated") stay paired.
function Get-RatedDownloadLinks {
    param([string]$Html, [double]$RateMin, [double]$RateMax)
    $rows = $Html -split '<tr>'
    foreach ($row in $rows) {
        $urlMatch = [regex]::Match($row, 'https://api\.modarchive\.org/downloads\.php\?moduleid=\d+#[^"''<>]+')
        if (-not $urlMatch.Success) { continue }
        if ($row -match 'Unrated</a>') { continue }
        $ratingMatch = [regex]::Match($row, 'Rated</a>\s*([\d.]+)\s*/\s*([\d.]+)')
        if (-not $ratingMatch.Success) { continue }
        $r = [double]$ratingMatch.Groups[1].Value
        if ($r -ge $RateMin -and $r -le $RateMax) {
            $urlMatch.Value
        }
    }
}

# The download URL looks like ...downloads.php?moduleid=123#name.ext, so the
# real filename is whatever follows the "#". Only the final extension counts.
function Test-FormatMatch {
    param([string]$FileName)
    if (-not $HasFormat) { return $true }
    if ($FileName -match '\.([^.]+)$') {
        return ($FormatList -contains $Matches[1].ToLower())
    }
    return $false
}

function Get-LinksFromPage {
    param([string]$Html)
    if ($HasRating) {
        $links = Get-RatedDownloadLinks -Html $Html -RateMin $RateMin -RateMax $RateMax
    } else {
        $links = Get-AllDownloadLinks -Html $Html
    }
    $links | Where-Object { Test-FormatMatch (($_ -split '#')[1]) }
}

function Get-Playlist {
    param([string]$ModUrl, [int]$Pages)
    $all = New-Object System.Collections.Generic.List[string]

    if ($Pages -le 1) {
        $html = Get-Html -Url $ModUrl
        Get-LinksFromPage -Html $html | ForEach-Object { $all.Add($_) }
    } else {
        Write-Host "Need to fetch $Pages pages of results. This may take a while..."
        for ($p = 1; $p -le $Pages; $p++) {
            $pct = [math]::Floor(($p * 100) / $Pages)
            Write-Host -NoNewline "`r$pct% completed"
            $html = Get-Html -Url "$ModUrl&page=$p"
            Get-LinksFromPage -Html $html | ForEach-Object { $all.Add($_) }
        }
        Write-Host ""
    }

    $unique = $all | Select-Object -Unique
    if ($Shuffle) { $unique = $unique | Sort-Object { Get-Random } }
    return $unique
}

$Global:CurrentPartialFile = $null
trap {
    if ($Global:CurrentPartialFile -and (Test-Path $Global:CurrentPartialFile)) {
        Write-Host "`n** Interrupted - removing partial file: $Global:CurrentPartialFile **"
        Remove-Item $Global:CurrentPartialFile -ErrorAction SilentlyContinue
    }
    break
}

function Save-Mod {
    param([string]$Url, [string]$Dest)
    $Global:CurrentPartialFile = $Dest
    try {
        Invoke-WebRequest -Uri $Url -OutFile $Dest -UseBasicParsing
        return $true
    } catch {
        Write-Warning "Download failed for $Url : $_"
        if (Test-Path $Dest) { Remove-Item $Dest -ErrorAction SilentlyContinue }
        return $false
    } finally {
        $Global:CurrentPartialFile = $null
    }
}

# ---------------------------------------------------------------------------
# Argument handling (equivalent to the bash getopts block)
# ---------------------------------------------------------------------------
Write-Host "ModArchive Downloaderr (PowerShell port)"

if ($Help) { Show-Usage; exit 0 }
if ($ListGenres) { Show-Genres; exit 0 }

$ModUrl = $null
$RandomMode = $false

if ($Section) {
    switch ($Section) {
        'uploads'    { $ModUrl = "http://modarchive.org/index.php?request=view_actions_uploads" }
        'new'        { $ModUrl = "http://modarchive.org/index.php?request=search&search_type=new_additions" }
        'featured'   { $ModUrl = "http://modarchive.org/index.php?request=view_chart&query=featured" }
        'favourites' { $ModUrl = "http://modarchive.org/index.php?request=view_top_favourites" }
        'downloads'  { $ModUrl = "http://modarchive.org/index.php?request=view_chart&query=tophits" }
        'topscore'   { $ModUrl = "http://modarchive.org/index.php?request=view_chart&query=topscore" }
        'random'     { $ModUrl = "http://modarchive.org/index.php?request=view_random"; $RandomMode = $true }
    }
} elseif ($Artist) {
    if ($Artist.Length -gt 31) {
        Write-Error "Search string '$Artist' is too long (over 31 characters)."
        exit 1
    }
    $ModUrl = "http://modarchive.org/index.php?query=$Artist&submit=Find&request=search&search_type=guessed_artist&order=5"
} elseif ($Module) {
    $ModUrl = "http://modarchive.org/index.php?request=search&query=$Module&submit=Find&search_type=filename_or_songtitle"
} elseif ($Genre) {
    if (-not $GenreTable.Contains($Genre)) {
        Write-Host "Unknown genre id: $Genre"
        Show-Genres
        exit 1
    }
    Write-Host "You have selected to download: $($GenreTable[$Genre])"
    $ModUrl = "http://modarchive.org/index.php?query=$Genre&request=search&search_type=genre"
} else {
    Show-Usage
    exit 1
}

if (-not $OutDir) {
    $cwd = (Get-Location).Path
    $typed = Read-Host "Where do you want to save the mods? [$cwd]"
    $OutDir = if ([string]::IsNullOrWhiteSpace($typed)) { $cwd } else { $typed }
}
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
Write-Host "Download path set to: $OutDir"

# ---------------------------------------------------------------------------
# Random mode: one module at a time, no playlist/pagination involved
# ---------------------------------------------------------------------------
if ($RandomMode) {
    $downloaded = 0
    while ($downloaded -lt $MaxTracks) {
        $html = Get-Html -Url $ModUrl
        $link = Get-AllDownloadLinks -Html $html | Select-Object -First 1
        if (-not $link) {
            Write-Warning "Could not resolve a random module, stopping."
            break
        }
        $fileName = ($link -split '#')[1]
        if (-not (Test-FormatMatch $fileName)) {
            Write-Host "Skipping $fileName (format not requested)"
            Start-Sleep -Seconds 1
            continue
        }
        $dest = Join-Path $OutDir $fileName
        if (Test-Path $dest) {
            Write-Host "Already exists: $dest"
            continue
        }
        Write-Host "Downloading (random) $fileName ..."
        if (Save-Mod -Url $link -Dest $dest) { $downloaded++ }
    }
    exit 0
}

# ---------------------------------------------------------------------------
# Normal (paginated) modes: genre, section, artist, module search
# ---------------------------------------------------------------------------
Write-Host "Parsing download pages.."
$firstHtml = Get-Html -Url $ModUrl
if (Test-NoResults -Html $firstHtml) {
    Write-Host "No results found, exiting.."
    exit 0
}
$pages = Get-PageCount -Html $firstHtml
if ($DebugMode) { Write-Host "DEBUG pages detected: $pages" }

Write-Host "Creating download queue playlist.."
$playlist = Get-Playlist -ModUrl $ModUrl -Pages $pages
$total = $playlist.Count
Write-Host "There are $total tracks in the download queue"

if ($total -eq 0) {
    Write-Host "Nothing matches the current filters."
    exit 0
}

$downloaded = 0
for ($i = 0; $i -lt $total; $i++) {
    $idx = $i + 1
    $songUrl = $playlist[$i]
    $fileName = ($songUrl -split '#')[1]
    $dest = Join-Path $OutDir $fileName

    if (Test-Path $dest) {
        Write-Host "$idx/$total - File already exists as $dest"
        continue
    }

    Write-Host "$idx/$total - Downloading $songUrl to $dest"
    if (Save-Mod -Url $songUrl -Dest $dest) {
        $downloaded++
        if ($downloaded -ge $MaxTracks) {
            Write-Host "$MaxTracks tracks downloaded as requested - exiting now..."
            break
        }
    }
}
