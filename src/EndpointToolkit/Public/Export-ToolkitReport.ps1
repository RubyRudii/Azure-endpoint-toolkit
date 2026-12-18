function Export-ToolkitReport {
    <#
    .SYNOPSIS
        Saves toolkit output as CSV, JSON or a self-contained HTML report.
    .DESCRIPTION
        The format is taken from -Format, or from the file extension when -Format is omitted.
        HTML reports are a single file with no external assets, so they can be emailed or
        attached to a ticket as-is. Every value is HTML-encoded.
    .PARAMETER SummaryProperty
        Property to count in the HTML summary cards. Defaults to ComplianceState when present.
    .EXAMPLE
        Get-DeviceComplianceReport | Export-ToolkitReport -Path .\compliance.html
    .EXAMPLE
        Find-StaleDevice | Export-ToolkitReport -Path .\stale.csv
    .EXAMPLE
        Get-EncryptionAudit | Export-ToolkitReport -Path .\encryption.html -Title 'Encryption audit' -SummaryProperty IsEncrypted
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowNull()]
        [psobject]$InputObject,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter()]
        [ValidateSet('Csv', 'Json', 'Html')]
        [string]$Format,

        [Parameter()]
        [string]$Title = 'Endpoint report',

        [Parameter()]
        [string]$SummaryProperty
    )

    begin {
        $items = [System.Collections.Generic.List[psobject]]::new()
    }

    process {
        if ($null -ne $InputObject) {
            $items.Add($InputObject)
        }
    }

    end {
        if (-not $Format) {
            $Format = switch ([System.IO.Path]::GetExtension($Path).ToLowerInvariant()) {
                '.csv' { 'Csv' }
                '.json' { 'Json' }
                { $_ -in '.html', '.htm' } { 'Html' }
                default { throw "Can't tell the format from '$Path'. Use a .csv, .json or .html extension, or pass -Format." }
            }
        }

        $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
        $directory = Split-Path -Path $fullPath -Parent
        if ($directory -and -not (Test-Path -LiteralPath $directory)) {
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
        }

        switch ($Format) {
            'Csv' {
                # Write dates as ISO 8601 UTC so the CSV reads the same in every locale and sorts correctly.
                $items | ForEach-Object {
                    $row = [ordered]@{}
                    foreach ($property in $_.PSObject.Properties) {
                        $value = $property.Value
                        if ($value -is [datetime]) {
                            $value = $value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
                        }
                        $row[$property.Name] = $value
                    }
                    [pscustomobject]$row
                } | Export-Csv -LiteralPath $fullPath -NoTypeInformation -Encoding utf8
            }
            'Json' {
                ConvertTo-Json -InputObject @($items) -Depth 5 | Set-Content -LiteralPath $fullPath -Encoding utf8
            }
            'Html' {
                $html = ConvertTo-ToolkitHtml -Items $items -Title $Title -SummaryProperty $SummaryProperty
                Set-Content -LiteralPath $fullPath -Value $html -Encoding utf8
            }
        }

        Get-Item -LiteralPath $fullPath
    }
}
