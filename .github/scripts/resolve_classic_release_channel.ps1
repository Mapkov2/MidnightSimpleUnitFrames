[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Tag
)

# The one place the Classic release channel is derived. Everything that
# publishes a Classic build - the release workflow, the packager and the
# CurseForge metadata correction - takes version, display name and release type
# from here, so a beta can never reach a store as an alpha because one caller
# spelled the channel itself.
#
# Accepted forms, both naming the same release:
#   classic-v<base>-alpha<number>  classic-v<base>-beta<number>   (release tag)
#   classic-v<base>-rc<number>                                    (release tag)
#   <base>-alpha<number>, <base>-beta<number>, <base>-rc<number>   (VERSION line)
#   classic-v<base>                <base>                         (stable release)
#   classic-v<major>.<minor>.<patch>  <major>.<minor>.<patch>      (stable patch release)
#
# The authored base is never int-cast: 6.05 and 6.5 are different releases.

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$candidate = $Tag.Trim() -replace '^refs/tags/', ''
# Keep all digits of the legacy decimal minor. Patch releases use an
# unpadded positive patch component and keep the authored minor as well.
if ($candidate -match '^(?:classic-v)?(?<base>(?:0|[1-9][0-9]*)\.[0-9]+(?:\.[1-9][0-9]*)?)$') {
    $base = $Matches["base"]
    return [pscustomobject][ordered]@{
        Base        = $base
        Channel     = "release"
        Number      = 0
        Version     = $base
        DisplayName = "MSUF_$base"
        ReleaseType = "release"
    }
}
# A prerelease keeps the authored decimal minor too (7.07-beta1 follows 7.06).
if ($candidate -notmatch '^(?:classic-v)?(?<base>(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:\.(?:0|[1-9][0-9]*))*)-(?<channel>alpha|beta|rc)(?<number>0|[1-9][0-9]*)$') {
    throw "Classic release must use 'classic-v<version>', 'classic-v<version>-alpha<number>', 'classic-v<version>-beta<number>' or 'classic-v<version>-rc<number>' without leading zeros. Got: $Tag"
}

$base = $Matches["base"]
$channel = $Matches["channel"]
$number = [int]$Matches["number"]
if ($channel -ceq "alpha") {
    $displayName = "MSUF_${base}A$number"
} elseif ($channel -ceq "rc") {
    $displayName = "MSUF_${base} RC$number"
} else {
    $displayName = "MSUF_${base} Beta $number"
}

return [pscustomobject][ordered]@{
    Base        = $base
    Channel     = $channel
    Number      = $number
    Version     = "$base-$channel$number"
    DisplayName = $displayName
    ReleaseType = if ($channel -ceq "rc") { "beta" } else { $channel }
}
