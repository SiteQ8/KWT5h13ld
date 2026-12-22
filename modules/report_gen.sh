#!/usr/bin/env bash
# Report on one page. Sourced by kwt5h13ld.sh

run_report_gen() {
    local report_file="${OUTPUT_FILE:-${REPORTS_DIR}/kwt5h13ld_report_${TIMESTAMP}.html}" rpt found=0
    title "Report on one page"

    escape() { sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }

    {
        cat <<'HTML'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>KWT5H13LD report</title>
<style>
body { max-width: 60rem; margin: 0 auto; padding: 2rem 1.25rem 4rem; background: #f5f8fc; color: #10233a; font: 1rem/1.6 system-ui, sans-serif; }
h1 { margin: 0; font-size: 1.75rem; }
h2 { margin: 2.5rem 0 .5rem; font-size: 1.2rem; }
p { margin: .25rem 0; color: #4c6077; }
pre { margin: 0; padding: 1rem 1.25rem; border: 1px solid #cfdae8; border-radius: 6px; background: #fff; font: .9375rem/1.6 ui-monospace, Menlo, Consolas, monospace; white-space: pre-wrap; overflow-wrap: anywhere; }
@media print { body { background: #fff; padding: 0; } pre { border: 0; padding: 0; } }
</style>
</head>
<body>
<h1>KWT5H13LD report</h1>
HTML
        echo "<p>$(hostname | escape), $(uname -r | escape), $(date '+%-d %B %Y, %H:%M')</p>"
        for rpt in "${REPORTS_DIR}"/*.txt; do
            [[ -f "${rpt}" ]] || continue
            found=$(( found + 1 ))
            echo "<h2>$(basename "${rpt}" .txt | escape)</h2>"
            echo "<pre>$(escape < "${rpt}")</pre>"
        done
        [[ ${found} -gt 0 ]] || echo "<p>There is no report in the folder yet. Run a module first.</p>"
        echo "</body>"
        echo "</html>"
    } > "${report_file}"

    echo "${found} reports on one page."
    echo "Report: ${report_file}"
}
