function ConvertTo-UtcDateTime {
    <#
    .SYNOPSIS
        Normalizes a Graph timestamp (string, DateTime or DateTimeOffset) to a UTC DateTime.
    .DESCRIPTION
        Graph reports devices that have never checked in as 0001-01-01T00:00:00Z.
        Those, and empty values, come back as $null so callers can treat them as "never synced".
    #>
    [CmdletBinding()]
    [OutputType([Nullable[datetime]])]
    param(
        [Parameter()]
        [AllowNull()]
        [object]$Value
    )

    if ($null -eq $Value -or ($Value -is [string] -and [string]::IsNullOrWhiteSpace($Value))) {
        return $null
    }

    $utc = switch ($Value) {
        { $_ -is [datetimeoffset] } { $_.UtcDateTime; break }
        { $_ -is [datetime] } { $_.ToUniversalTime(); break }
        default {
            [datetimeoffset]::Parse(
                [string]$_,
                [System.Globalization.CultureInfo]::InvariantCulture,
                [System.Globalization.DateTimeStyles]::AssumeUniversal
            ).UtcDateTime
        }
    }

    if ($utc.Year -le 1) {
        return $null
    }

    return $utc
}
