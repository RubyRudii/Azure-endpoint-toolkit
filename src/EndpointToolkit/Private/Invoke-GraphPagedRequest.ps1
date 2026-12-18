function Invoke-GraphPagedRequest {
    <#
    .SYNOPSIS
        Calls a Microsoft Graph collection endpoint and follows @odata.nextLink until every page is read.
    .DESCRIPTION
        Wraps Invoke-MgGraphRequest so the rest of the module never has to think about paging.
        Items are written to the pipeline one at a time as each page arrives.
    #>
    [CmdletBinding()]
    [OutputType([psobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Uri
    )

    $nextUri = $Uri
    $page = 0

    while ($nextUri) {
        $page++
        Write-Verbose "Graph GET page $page : $nextUri"
        $response = Invoke-MgGraphRequest -Method GET -Uri $nextUri -OutputType PSObject -ErrorAction Stop

        if ($response.PSObject.Properties.Name -contains 'value') {
            foreach ($item in @($response.value)) {
                $item
            }
        }

        $nextUri = $null
        if ($response.PSObject.Properties.Name -contains '@odata.nextLink') {
            $nextUri = $response.'@odata.nextLink'
        }
    }
}
