function ConvertTo-ToolkitHtml {
    <#
    .SYNOPSIS
        Builds a single-file HTML report (summary cards plus a sortable table) from toolkit records.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[psobject]]$Items,

        [Parameter(Mandatory)]
        [string]$Title,

        [Parameter()]
        [string]$SummaryProperty
    )

    $encode = { param($value) [System.Net.WebUtility]::HtmlEncode([string]$value) }

    $columns = @()
    if ($Items.Count -gt 0) {
        $columns = @($Items[0].PSObject.Properties.Name)
    }

    if (-not $SummaryProperty -and $columns -contains 'ComplianceState') {
        $SummaryProperty = 'ComplianceState'
    }

    # Summary cards
    $cards = [System.Text.StringBuilder]::new()
    [void]$cards.Append(('<div class="card total"><span class="n">{0}</span><span class="l">Total</span></div>' -f $Items.Count))
    if ($SummaryProperty -and $columns -contains $SummaryProperty) {
        $groups = $Items | Group-Object -Property $SummaryProperty | Sort-Object -Property Count -Descending
        foreach ($group in $groups) {
            $label = if ([string]::IsNullOrEmpty($group.Name)) { '(blank)' } else { $group.Name }
            $tone = switch -Regex ($label) {
                '^(compliant|True)$' { 'good'; break }
                '^(noncompliant|False|error|conflict)$' { 'bad'; break }
                default { 'neutral' }
            }
            [void]$cards.Append(('<div class="card {0}"><span class="n">{1}</span><span class="l">{2}</span></div>' -f $tone, $group.Count, (& $encode $label)))
        }
    }

    # Table
    $table = [System.Text.StringBuilder]::new()
    if ($Items.Count -eq 0) {
        [void]$table.Append('<p class="empty">No records matched.</p>')
    }
    else {
        [void]$table.Append('<table><thead><tr>')
        foreach ($column in $columns) {
            [void]$table.Append(('<th>{0}</th>' -f (& $encode $column)))
        }
        [void]$table.Append('</tr></thead><tbody>')
        foreach ($item in $Items) {
            [void]$table.Append('<tr>')
            foreach ($column in $columns) {
                $value = $item.$column
                if ($value -is [datetime]) {
                    $value = $value.ToString('yyyy-MM-dd HH:mm') + ' UTC'
                }
                $class = ''
                if ($column -eq $SummaryProperty) {
                    $class = switch -Regex ([string]$value) {
                        '^(compliant|True)$' { ' class="good"'; break }
                        '^(noncompliant|False|error|conflict)$' { ' class="bad"'; break }
                        default { '' }
                    }
                }
                [void]$table.Append(('<td{0}>{1}</td>' -f $class, (& $encode $value)))
            }
            [void]$table.Append('</tr>')
        }
        [void]$table.Append('</tbody></table>')
    }

    $generated = [datetime]::UtcNow.ToString('yyyy-MM-dd HH:mm') + ' UTC'

    return @"
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$(& $encode $Title)</title>
<style>
  :root { --bg:#0f1720; --panel:#16212d; --line:#243344; --text:#e6edf3; --muted:#8b9bb0; --good:#3fb950; --bad:#f85149; --accent:#4aa3ff; }
  * { box-sizing:border-box; }
  body { margin:0; padding:32px; background:var(--bg); color:var(--text); font:14px/1.5 "Segoe UI", system-ui, -apple-system, sans-serif; }
  header { display:flex; justify-content:space-between; align-items:baseline; flex-wrap:wrap; gap:8px; margin-bottom:24px; }
  h1 { margin:0; font-size:22px; font-weight:600; }
  .meta { color:var(--muted); font-size:12px; }
  .cards { display:flex; flex-wrap:wrap; gap:12px; margin-bottom:24px; }
  .card { background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--muted); border-radius:8px; padding:12px 18px; min-width:140px; display:flex; flex-direction:column; }
  .card.total { border-left-color:var(--accent); } .card.good { border-left-color:var(--good); } .card.bad { border-left-color:var(--bad); }
  .card .n { font-size:26px; font-weight:600; font-variant-numeric:tabular-nums; } .card .l { color:var(--muted); font-size:12px; text-transform:uppercase; letter-spacing:.04em; }
  .wrap { overflow-x:auto; border:1px solid var(--line); border-radius:8px; }
  table { width:100%; border-collapse:collapse; background:var(--panel); }
  th, td { padding:8px 12px; text-align:left; border-bottom:1px solid var(--line); white-space:nowrap; }
  th { position:sticky; top:0; background:#1c2a39; color:var(--muted); font-size:12px; font-weight:600; cursor:pointer; user-select:none; }
  th:hover { color:var(--text); }
  tbody tr:hover { background:#1b2735; }
  td.good { color:var(--good); } td.bad { color:var(--bad); font-weight:600; }
  .empty { color:var(--muted); }
  footer { margin-top:16px; color:var(--muted); font-size:12px; }
</style>
</head>
<body>
<header><h1>$(& $encode $Title)</h1><span class="meta">Generated $generated by azure-endpoint-toolkit</span></header>
<section class="cards">$($cards.ToString())</section>
<div class="wrap">$($table.ToString())</div>
<footer>Click a column header to sort.</footer>
<script>
document.querySelectorAll('th').forEach(function (th, i) {
  th.addEventListener('click', function () {
    var tbody = th.closest('table').tBodies[0];
    var asc = th.dataset.dir !== 'asc'; th.dataset.dir = asc ? 'asc' : 'desc';
    Array.from(tbody.rows).sort(function (a, b) {
      var x = a.cells[i].textContent, y = b.cells[i].textContent, nx = parseFloat(x), ny = parseFloat(y);
      var c = (!isNaN(nx) && !isNaN(ny)) ? nx - ny : x.localeCompare(y);
      return asc ? c : -c;
    }).forEach(function (r) { tbody.appendChild(r); });
  });
});
</script>
</body>
</html>
"@
}
