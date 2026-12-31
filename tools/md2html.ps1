# Modern, high-craft Markdown -> HTML converter
# Features: KaTeX (lazy), Prism.js (lazy), CSS content-visibility virtualization,
# figure lightbox, scroll-spy TOC, reading progress bar, Ctrl+K quick-jump,
# mobile slide-over drawer, volume completion tracking, and Vol 09 Quiz Mode.
param(
    [Parameter(Mandatory = $true)][string]$InputPath,
    [Parameter(Mandatory = $true)][string]$OutputPath,
    [string]$Title = "",
    [string]$CurrentDoc = ""
)

$ErrorActionPreference = 'Stop'

function EscHtml([string]$s) {
    if ([string]::IsNullOrEmpty($s)) { return "" }
    return $s.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;')
}

$suiteDocs = @(
    @{ Id = "00_Job_Market_Analysis_and_Master_Syllabus"; File = "00_Agentic_AI_Job_Market_Analysis_and_Master_Syllabus.html"; Title = "00. Market Analysis & Syllabus"; Icon = "📊" },
    @{ Id = "01_Agent_Foundations_and_Cognitive_Architectures"; File = "01_Agent_Foundations_and_Cognitive_Architectures.html"; Title = "01. Foundations & Architectures"; Icon = "🧠" },
    @{ Id = "02_Tool_Use_Function_Calling_and_Protocols"; File = "02_Tool_Use_Function_Calling_and_Protocols.html"; Title = "02. Tool Use, MCP & Protocols"; Icon = "🔌" },
    @{ Id = "03_Memory_Context_Engineering_and_Agentic_RAG"; File = "03_Memory_Context_Engineering_and_Agentic_RAG.html"; Title = "03. Memory & Agentic RAG"; Icon = "💾" },
    @{ Id = "04_Multi_Agent_Systems_and_Orchestration"; File = "04_Multi_Agent_Systems_and_Orchestration.html"; Title = "04. Multi-Agent Orchestration"; Icon = "🤖" },
    @{ Id = "05_Evaluation_Observability_and_Reliability"; File = "05_Evaluation_Observability_and_Reliability.html"; Title = "05. Evals & Observability"; Icon = "📈" },
    @{ Id = "06_Security_Guardrails_and_Enterprise_Governance"; File = "06_Security_Guardrails_and_Enterprise_Governance.html"; Title = "06. Security & Governance"; Icon = "🛡️" },
    @{ Id = "07_Production_Architecture_Deployment_and_LLMOps"; File = "07_Production_Architecture_Deployment_and_LLMOps.html"; Title = "07. Production & LLMOps"; Icon = "⚙️" },
    @{ Id = "08_System_Design_Blueprints_and_Case_Studies"; File = "08_System_Design_Blueprints_and_Case_Studies.html"; Title = "08. System Design Case Studies"; Icon = "📐" },
    @{ Id = "09_Agentic_AI_Hard_Question_Bank_and_Solutions"; File = "09_Agentic_AI_Hard_Question_Bank_and_Solutions.html"; Title = "09. Hard Question Bank (120 Qs)"; Icon = "🎯" }
)

# Find current index, prev/next docs, and estimate reading time
$curIdx = -1
for ($idx = 0; $idx -lt $suiteDocs.Count; $idx++) {
    if ($suiteDocs[$idx].Id -eq $CurrentDoc) { $curIdx = $idx; break }
}
$prevDoc = if ($curIdx -gt 0) { $suiteDocs[$curIdx - 1] } else { $null }
$nextDoc = if ($curIdx -ge 0 -and $curIdx -lt ($suiteDocs.Count - 1)) { $suiteDocs[$curIdx + 1] } else { $null }

$rawContent = [System.IO.File]::ReadAllText($InputPath, [System.Text.Encoding]::UTF8)
$wordCount = ([regex]::Matches($rawContent, '\S+')).Count
$readMins = [Math]::Max(5, [int][Math]::Ceiling($wordCount / 220.0))
$lines = $rawContent -split "\r?\n"

$htmlBody = New-Object System.Text.StringBuilder
$tocItems = New-Object System.Collections.Generic.List[psobject]

$i = 0
$n = $lines.Count

function FormatInline([string]$text) {
    if ([string]::IsNullOrEmpty($text)) { return "" }
    $text = $text -replace '\\\$', '&#36;'

    $mathTokens = New-Object System.Collections.Generic.List[string]
    $text = [regex]::Replace($text, '(?s)\$\$(.+?)\$\$', {
        param($m)
        $idx = $mathTokens.Count
        $mathTokens.Add("<span class=""math-display"">`$`$$($m.Groups[1].Value)`$`$</span>")
        return "___MATH_DISP_${idx}___"
    })

    $text = [regex]::Replace($text, '(?<![\$\w])\$([^\s\$][^\$]*?[^\s\$]|[^\s\$])\$(?![\$\w])', {
        param($m)
        $idx = $mathTokens.Count
        $mathTokens.Add("<span class=""math-inline"">`$$($m.Groups[1].Value)`$</span>")
        return "___MATH_INL_${idx}___"
    })

    $codeTokens = New-Object System.Collections.Generic.List[string]
    $text = [regex]::Replace($text, '`([^`]+)`', {
        param($m)
        $idx = $codeTokens.Count
        $codeTokens.Add("<code>$(EscHtml $m.Groups[1].Value)</code>")
        return "___CODE_${idx}___"
    })

    $text = EscHtml $text
    $text = [regex]::Replace($text, '\*\*([^*]+)\*\*', '<strong>$1</strong>')
    $text = [regex]::Replace($text, '(?<!\*)\*([^*]+)\*(?!\*)', '<em>$1</em>')
    $text = [regex]::Replace($text, '\[([^\]]+)\]\(([^)]+)\)', '<a href="$2" target="_blank" rel="noopener">$1</a>')

    for ($k = 0; $k -lt $codeTokens.Count; $k++) {
        $text = $text.Replace("___CODE_${k}___", $codeTokens[$k])
    }
    for ($k = 0; $k -lt $mathTokens.Count; $k++) {
        $text = $text.Replace("___MATH_DISP_${k}___", $mathTokens[$k])
        $text = $text.Replace("___MATH_INL_${k}___", $mathTokens[$k])
    }
    return $text
}

$inSection = $false
$isQuizDoc = ($CurrentDoc -eq "09_Agentic_AI_Hard_Question_Bank_and_Solutions")
$inQuizAnswer = $false

while ($i -lt $n) {
    $line = $lines[$i]
    $trim = $line.Trim()

    if ($trim -eq '' -or $trim -eq '[TOC]') { $i++; continue }

    if ($trim -eq '---') {
        if ($inQuizAnswer) { [void]$htmlBody.Append("</div></div>`n"); $inQuizAnswer = $false }
        [void]$htmlBody.Append("<hr class=""doc-divider"">`n")
        $i++; continue
    }

    # Standalone image / diagram figure: ![Caption](path)
    if ($trim -match '^!\[([^\]]*)\]\(([^)]+)\)$') {
        $alt = EscHtml $matches[1]
        $src = EscHtml $matches[2]
        [void]$htmlBody.Append("<figure class=""doc-figure""><div class=""figure-frame""><img src=""$src"" alt=""$alt"" loading=""lazy"" decoding=""async"" onclick=""openLightbox(this)""><span class=""figure-zoom-hint"">Click to zoom</span></div>$(if ($alt) { "<figcaption>$alt</figcaption>" })</figure>`n")
        $i++; continue
    }

    # Display math block $$
    if ($trim.StartsWith('$$')) {
        $mathLines = @($line)
        if (-not $trim.EndsWith('$$') -or $trim -eq '$$') {
            $i++
            while ($i -lt $n) {
                $mathLines += $lines[$i]
                if ($lines[$i].Trim().EndsWith('$$')) { $i++; break }
                $i++
            }
        } else {
            $i++
        }
        $mathContent = ($mathLines -join "`n") -replace '\\\$', '&#36;'
        [void]$htmlBody.Append("<div class=""math-block"">`n$mathContent`n</div>`n")
        continue
    }

    # Code block ```
    if ($trim.StartsWith('```')) {
        $lang = $trim.Substring(3).Trim()
        if ($lang -eq '') { $lang = 'text' }
        $i++
        $code = @()
        while ($i -lt $n -and -not $lines[$i].Trim().StartsWith('```')) {
            $code += $lines[$i]
            $i++
        }
        $i++
        $codeStr = EscHtml ($code -join "`n")
        $headerHtml = "<div class=""code-header""><span class=""code-lang"">$lang</span><button class=""copy-btn"" onclick=""copyCode(this)"">Copy</button></div>"
        [void]$htmlBody.Append("<div class=""code-container"">$headerHtml<pre><code class=""language-$lang"">$codeStr</code></pre></div>`n")
        continue
    }

    # Headings # .. ####
    if ($trim -match '^(#{1,4})\s+(.*)$') {
        $lvl = $matches[1].Length
        $htext = $matches[2]
        $slug = ($htext -replace '[^\w\s-]', '' -replace '\s+', '-').ToLower()
        if ([string]::IsNullOrEmpty($slug)) { $slug = "heading-$i" }
        $slug = "$slug-$i"

        if ($lvl -le 2) {
            if ($inQuizAnswer) { [void]$htmlBody.Append("</div></div>`n"); $inQuizAnswer = $false }
            if ($inSection) { [void]$htmlBody.Append("</section>`n") }
            $secClass = if ($isQuizDoc -and $lvl -eq 2 -and $htext -match '^Q\d+\.') { "doc-section question-card" } else { "doc-section" }
            [void]$htmlBody.Append("<section class=""$secClass"">`n")
            $inSection = $true
        }

        if ($isQuizDoc -and $lvl -eq 3 -and $htext -match '^Model Answer') {
            $inQuizAnswer = $true
            [void]$htmlBody.Append("<div class=""quiz-answer-wrap""><button class=""quiz-reveal-btn"" onclick=""toggleQuizAnswer(this)"">👁️ Reveal Staff-Level Model Answer</button><div class=""quiz-answer-body"">`n")
        }

        $renderedTitle = FormatInline $htext
        if ($lvl -le 2) {
            $tocItems.Add([PSCustomObject]@{ Level = $lvl; Title = $htext; Id = $slug })
        }
        [void]$htmlBody.Append("<h$lvl id=""$slug"" class=""doc-heading doc-h$lvl""><a href=""#$slug"" class=""heading-anchor"">#</a> $renderedTitle</h$lvl>`n")
        $i++; continue
    }

    # Callouts
    if ($trim.StartsWith('>')) {
        $cbuf = @()
        while ($i -lt $n -and $lines[$i].Trim().StartsWith('>')) {
            $cbuf += ($lines[$i].Trim() -replace '^>\s?', '')
            $i++
        }
        $kind = 'NOTE'
        if ($cbuf.Count -gt 0 -and $cbuf[0] -match '^\[!(\w+)\]\s*(.*)$') {
            $kind = $matches[1].ToUpper()
            $rest = $matches[2]
            if ($rest) { $cbuf[0] = $rest } else { $cbuf = $cbuf[1..($cbuf.Count)] }
        }
        $icon = switch ($kind) { 'WARNING' { '⚠️' } 'CAUTION' { '🛑' } 'TIP' { '💡' } 'IMPORTANT' { '📌' } default { 'ℹ️' } }
        $calloutTitle = switch ($kind) { 'WARNING' { 'PRODUCTION PITFALL' } 'CAUTION' { 'CAUTION' } 'TIP' { 'STAFF-LEVEL TIP' } 'IMPORTANT' { 'KEY INSIGHT' } default { 'NOTE' } }
        $kindClass = "callout-" + $kind.ToLower()

        [void]$htmlBody.Append("<div class=""callout $kindClass"">`n<div class=""callout-header""><span class=""callout-icon"">$icon</span> <span class=""callout-title"">$calloutTitle</span></div>`n<div class=""callout-content"">`n")
        foreach ($cb in $cbuf) {
            if ($cb.Trim() -ne '') {
                [void]$htmlBody.Append("<p>$(FormatInline $cb)</p>`n")
            }
        }
        [void]$htmlBody.Append("</div>`n</div>`n")
        continue
    }

    # Tables
    if ($trim.StartsWith('|')) {
        $rows = @()
        while ($i -lt $n -and $lines[$i].Trim().StartsWith('|')) {
            $rows += $lines[$i].Trim()
            $i++
        }
        $tableData = @()
        foreach ($r in $rows) {
            if ($r -match '^\|[\s:\-\|]+\|$') { continue }
            $cells = $r.Trim('|').Split('|') | ForEach-Object { $_.Trim() }
            $tableData += , @($cells)
        }
        if ($tableData.Count -gt 0) {
            [void]$htmlBody.Append("<div class=""table-responsive""><table class=""doc-table"">`n<thead><tr>`n")
            foreach ($th in $tableData[0]) { [void]$htmlBody.Append("<th>$(FormatInline $th)</th>`n") }
            [void]$htmlBody.Append("</tr></thead>`n<tbody>`n")
            for ($r = 1; $r -lt $tableData.Count; $r++) {
                [void]$htmlBody.Append("<tr>`n")
                foreach ($td in $tableData[$r]) { [void]$htmlBody.Append("<td>$(FormatInline $td)</td>`n") }
                [void]$htmlBody.Append("</tr>`n")
            }
            [void]$htmlBody.Append("</tbody></table></div>`n")
        }
        continue
    }

    # Bullet lists
    if ($line -match '^(\s*)[-*]\s+(.*)$') {
        [void]$htmlBody.Append("<ul class=""doc-list"">`n")
        while ($i -lt $n -and $lines[$i] -match '^(\s*)[-*]\s+(.*)$') {
            [void]$htmlBody.Append("<li>$(FormatInline $matches[2])</li>`n")
            $i++
        }
        [void]$htmlBody.Append("</ul>`n")
        continue
    }

    # Numbered lists
    if ($line -match '^\s*\d+[.)]\s+(.*)$') {
        [void]$htmlBody.Append("<ol class=""doc-list-ordered"">`n")
        while ($i -lt $n -and $lines[$i] -match '^\s*\d+[.)]\s+(.*)$') {
            [void]$htmlBody.Append("<li>$(FormatInline $matches[1])</li>`n")
            $i++
        }
        [void]$htmlBody.Append("</ol>`n")
        continue
    }

    # Paragraph
    $pbuf = @($trim)
    $i++
    while ($i -lt $n) {
        $nx = $lines[$i].Trim()
        if ($nx -eq '' -or $nx -match '^(#{1,4}\s|```|>|\||[-*]\s|\d+[.)]\s|---$|\$\$|\[TOC\]|!\[)') { break }
        $pbuf += $nx
        $i++
    }
    $paraText = ($pbuf -join ' ')
    [void]$htmlBody.Append("<p class=""doc-paragraph"">$(FormatInline $paraText)</p>`n")
}
if ($inQuizAnswer) { [void]$htmlBody.Append("</div></div>`n") }
if ($inSection) { [void]$htmlBody.Append("</section>`n") }

# In-page TOC
$inPageToc = New-Object System.Text.StringBuilder
[void]$inPageToc.Append("<nav class=""toc-nav""><div class=""toc-header"">On This Page</div><ul class=""toc-list"">`n")
$tocJsonItems = New-Object System.Collections.Generic.List[string]
foreach ($item in $tocItems) {
    $indentClass = "toc-level-" + $item.Level
    $escapedTitle = EscHtml $item.Title
    [void]$inPageToc.Append("<li class=""$indentClass""><a href=""#$($item.Id)"" data-toc-id=""$($item.Id)"">$escapedTitle</a></li>`n")
    $jTitle = ($item.Title -replace '\\', '\\' -replace '"', '\"')
    $tocJsonItems.Add("{`"id`":`"$($item.Id)`",`"title`":`"$jTitle`"}")
}
[void]$inPageToc.Append("</ul></nav>`n")
$tocJson = "[" + ($tocJsonItems -join ",") + "]"

# Sidebar nav
$sidebarNav = New-Object System.Text.StringBuilder
[void]$sidebarNav.Append("<ul class=""nav-links"" id=""volumeNavList"">`n")
foreach ($doc in $suiteDocs) {
    $isActive = if ($doc.Id -eq $CurrentDoc) { "active" } else { "" }
    [void]$sidebarNav.Append("<li class=""$isActive"" data-doc-id=""$($doc.Id)""><a href=""$($doc.File)""><span class=""nav-icon"">$($doc.Icon)</span> <span class=""nav-title"">$($doc.Title)</span><span class=""nav-done-dot"" title=""Completed"">✓</span></a></li>`n")
}
[void]$sidebarNav.Append("</ul>`n")

# Quiz toolbar for Vol 09
$quizToolbar = ""
if ($isQuizDoc) {
    $quizToolbar = @"
<div class="quiz-toolbar">
    <div class="quiz-toolbar-left">
        <button id="quizModeBtn" class="quiz-mode-toggle" onclick="toggleQuizMode()">🎯 Quiz Mode: OFF (Show All Answers)</button>
        <span class="quiz-count-badge" id="quizCountBadge">120 Questions</span>
    </div>
    <input type="text" id="quizSearchInput" class="quiz-filter-input" placeholder="Filter questions by topic (e.g. MCP, Loop, Cache, CaMeL, Saga)..." onkeyup="filterQuestions()">
</div>
"@
}

# Prev/Next footer cards
$prevHtml = if ($prevDoc) {
    "<a href=""$($prevDoc.File)"" class=""pager-card pager-prev""><span class=""pager-label"">← Previous Module</span><span class=""pager-title"">$($prevDoc.Icon) $($prevDoc.Title)</span></a>"
} else { "<div></div>" }
$nextHtml = if ($nextDoc) {
    "<a href=""$($nextDoc.File)"" class=""pager-card pager-next""><span class=""pager-label"">Next Module →</span><span class=""pager-title"">$($nextDoc.Icon) $($nextDoc.Title)</span></a>"
} else { "<div></div>" }

$docxFile = $OutputPath -replace '^.*[\\/]', '' -replace '\.html$', '.docx'
if ($CurrentDoc -eq "00_Job_Market_Analysis_and_Master_Syllabus") {
    $docxFile = "00_Agentic_AI_Job_Market_Analysis_and_Master_Syllabus.docx"
}

$fullHtml = @"
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>$(EscHtml $Title) | Agentic AI Study Suite</title>
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Fira+Code:wght@400;500&family=Inter:wght@400;500;600;700;800&display=swap" rel="stylesheet">
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/katex@0.16.9/dist/katex.min.css" media="print" onload="this.media='all'">
    <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/prism/1.29.0/themes/prism-tomorrow.min.css" media="print" onload="this.media='all'">
    <style>
        :root {
            --bg-primary: #090d1a;
            --bg-secondary: #111827;
            --bg-elevated: #1e293b;
            --bg-tertiary: #283548;
            --text-primary: #f8fafc;
            --text-secondary: #cbd5e1;
            --text-muted: #64748b;
            --accent: #38bdf8;
            --accent-2: #a855f7;
            --accent-glow: rgba(56, 189, 248, 0.22);
            --border: #1e293b;
            --border-strong: #334155;
            --code-bg: #070b14;
            --callout-warn-bg: rgba(245, 158, 11, 0.10);
            --callout-warn-border: #f59e0b;
            --callout-tip-bg: rgba(16, 185, 129, 0.10);
            --callout-tip-border: #10b981;
            --callout-imp-bg: rgba(168, 85, 247, 0.10);
            --callout-imp-border: #a855f7;
            --callout-note-bg: rgba(56, 189, 248, 0.10);
            --callout-note-border: #38bdf8;
            --sidebar-width: 290px;
            --toc-width: 250px;
        }

        body.light-theme {
            --bg-primary: #ffffff;
            --bg-secondary: #f8fafc;
            --bg-elevated: #f1f5f9;
            --bg-tertiary: #e2e8f0;
            --text-primary: #0f172a;
            --text-secondary: #334155;
            --text-muted: #64748b;
            --accent: #0284c7;
            --accent-2: #7e22ce;
            --accent-glow: rgba(2, 132, 199, 0.15);
            --border: #e2e8f0;
            --border-strong: #cbd5e1;
            --code-bg: #0f172a;
            --callout-warn-bg: #fffbeb;
            --callout-tip-bg: #ecfdf5;
            --callout-imp-bg: #faf5ff;
            --callout-note-bg: #f0f9ff;
        }

        * { box-sizing: border-box; margin: 0; padding: 0; }
        html { scroll-behavior: smooth; }
        body {
            font-family: 'Inter', -apple-system, BlinkMacSystemFont, sans-serif;
            background-color: var(--bg-primary);
            color: var(--text-primary);
            line-height: 1.7;
            font-size: 15.5px;
            display: flex;
            min-height: 100vh;
            overflow-x: hidden;
        }

        /* Top Reading Progress Bar */
        #readingProgress {
            position: fixed;
            top: 0;
            left: 0;
            width: 100%;
            height: 3px;
            background: linear-gradient(90deg, var(--accent), var(--accent-2));
            transform-origin: left center;
            transform: scaleX(0);
            z-index: 999;
            pointer-events: none;
        }

        /* Mobile Top Bar */
        .mobile-topbar {
            display: none;
            position: fixed;
            top: 0;
            left: 0;
            right: 0;
            height: 56px;
            background: rgba(17, 24, 39, 0.92);
            backdrop-filter: blur(12px);
            border-bottom: 1px solid var(--border-strong);
            padding: 0 14px;
            align-items: center;
            justify-content: space-between;
            z-index: 150;
        }
        body.light-theme .mobile-topbar {
            background: rgba(248, 250, 252, 0.92);
        }
        .mobile-menu-btn, .mobile-search-btn {
            min-width: 44px;
            min-height: 44px;
            display: inline-flex;
            align-items: center;
            justify-content: center;
            background: var(--bg-elevated);
            border: 1px solid var(--border-strong);
            color: var(--text-primary);
            border-radius: 8px;
            font-size: 18px;
            cursor: pointer;
        }
        .mobile-brand {
            font-size: 14px;
            font-weight: 700;
            color: var(--text-primary);
            white-space: nowrap;
            overflow: hidden;
            text-overflow: ellipsis;
            padding: 0 10px;
        }
        .sidebar-backdrop {
            display: none;
            position: fixed;
            inset: 0;
            background: rgba(0, 0, 0, 0.6);
            backdrop-filter: blur(2px);
            z-index: 190;
        }
        .sidebar-backdrop.open { display: block; }

        /* Left Sidebar */
        aside.sidebar {
            width: var(--sidebar-width);
            background-color: var(--bg-secondary);
            border-right: 1px solid var(--border-strong);
            height: 100vh;
            position: fixed;
            top: 0;
            left: 0;
            overflow-y: auto;
            display: flex;
            flex-direction: column;
            z-index: 200;
            contain: layout style paint;
            transition: transform 0.25s ease;
        }
        .sidebar-header {
            padding: 18px;
            border-bottom: 1px solid var(--border-strong);
        }
        .sidebar-header h2 {
            font-size: 15px;
            font-weight: 800;
            background: linear-gradient(135deg, var(--accent), var(--accent-2));
            -webkit-background-clip: text;
            -webkit-text-fill-color: transparent;
            display: flex;
            align-items: center;
            gap: 8px;
        }
        .sidebar-header p {
            font-size: 11px;
            color: var(--text-muted);
            margin-top: 4px;
            text-transform: uppercase;
            letter-spacing: 0.5px;
            font-weight: 600;
        }
        .sidebar-search {
            padding: 12px 16px;
            border-bottom: 1px solid var(--border);
            display: flex;
            flex-direction: column;
            gap: 8px;
        }
        .quick-jump-trigger {
            width: 100%;
            padding: 8px 12px;
            background: var(--bg-primary);
            border: 1px solid var(--border-strong);
            border-radius: 7px;
            color: var(--text-muted);
            font-size: 12.5px;
            display: flex;
            justify-content: space-between;
            align-items: center;
            cursor: pointer;
            transition: border-color 0.15s;
        }
        .quick-jump-trigger:hover { border-color: var(--accent); color: var(--text-primary); }
        .kbd-hint {
            font-family: 'Fira Code', monospace;
            font-size: 10.5px;
            background: var(--bg-elevated);
            padding: 2px 6px;
            border-radius: 4px;
            border: 1px solid var(--border-strong);
        }
        .sidebar-search input {
            width: 100%;
            padding: 7px 11px;
            background: var(--bg-elevated);
            border: 1px solid var(--border-strong);
            border-radius: 6px;
            color: var(--text-primary);
            font-size: 12.5px;
            outline: none;
        }
        .sidebar-search input:focus { border-color: var(--accent); }
        nav.nav-container { padding: 10px 8px; flex: 1; }
        .nav-links { list-style: none; }
        .nav-links li { margin-bottom: 3px; }
        .nav-links a {
            display: flex;
            align-items: center;
            gap: 9px;
            padding: 8px 11px;
            color: var(--text-secondary);
            text-decoration: none;
            border-radius: 7px;
            font-size: 13px;
            font-weight: 500;
            transition: background-color 0.15s, color 0.15s;
        }
        .nav-links a:hover { background-color: var(--bg-elevated); color: var(--text-primary); text-decoration: none; }
        .nav-links li.active a {
            background-color: var(--accent-glow);
            color: var(--accent);
            font-weight: 600;
        }
        .nav-title { flex: 1; }
        .nav-done-dot {
            display: none;
            font-size: 11px;
            color: #10b981;
            font-weight: 700;
        }
        .nav-links li.completed .nav-done-dot { display: inline; }
        .sidebar-footer {
            padding: 12px 16px;
            border-top: 1px solid var(--border-strong);
            display: flex;
            align-items: center;
            justify-content: space-between;
            font-size: 12px;
            color: var(--text-muted);
        }
        .theme-toggle {
            background: var(--bg-elevated);
            border: 1px solid var(--border-strong);
            color: var(--text-secondary);
            padding: 5px 10px;
            border-radius: 6px;
            cursor: pointer;
            font-size: 12px;
            font-weight: 600;
        }
        .theme-toggle:hover { border-color: var(--accent); color: var(--text-primary); }

        /* Main Layout */
        main.main-wrapper {
            margin-left: var(--sidebar-width);
            flex: 1;
            display: flex;
            justify-content: center;
            padding: 36px 48px 80px 48px;
            max-width: 1520px;
            width: 100%;
        }
        article.content-area {
            flex: 1;
            max-width: 860px;
            min-width: 0;
        }
        .doc-section {
            content-visibility: auto;
            contain-intrinsic-size: auto 500px;
        }

        /* Document Header */
        .doc-header {
            margin-bottom: 28px;
            padding-bottom: 20px;
            border-bottom: 1px solid var(--border-strong);
        }
        .doc-meta-row {
            display: flex;
            flex-wrap: wrap;
            align-items: center;
            justify-content: space-between;
            gap: 12px;
            margin-bottom: 12px;
        }
        .doc-subtitle {
            font-size: 12px;
            color: var(--accent);
            font-weight: 700;
            text-transform: uppercase;
            letter-spacing: 0.7px;
        }
        .doc-badges {
            display: flex;
            align-items: center;
            gap: 8px;
            flex-wrap: wrap;
        }
        .meta-pill {
            font-size: 12px;
            padding: 4px 10px;
            border-radius: 999px;
            background: var(--bg-elevated);
            border: 1px solid var(--border-strong);
            color: var(--text-secondary);
            font-weight: 500;
            text-decoration: none;
        }
        .meta-pill:hover { border-color: var(--accent); color: var(--accent); text-decoration: none; }
        .complete-btn {
            font-size: 12px;
            padding: 5px 12px;
            border-radius: 999px;
            background: var(--bg-elevated);
            border: 1px solid var(--border-strong);
            color: var(--text-secondary);
            font-weight: 600;
            cursor: pointer;
            transition: all 0.15s;
        }
        .complete-btn.is-done {
            background: rgba(16, 185, 129, 0.16);
            border-color: #10b981;
            color: #10b981;
        }
        h1.doc-title {
            font-size: 34px;
            font-weight: 800;
            line-height: 1.22;
            letter-spacing: -0.8px;
            color: var(--text-primary);
        }

        /* Right TOC Rail */
        aside.toc-rail {
            width: var(--toc-width);
            margin-left: 40px;
            position: sticky;
            top: 36px;
            max-height: calc(100vh - 72px);
            overflow-y: auto;
            font-size: 12px;
            border-left: 1px solid var(--border-strong);
            padding-left: 16px;
            display: none;
            contain: layout style paint;
        }
        @media (min-width: 1240px) { aside.toc-rail { display: block; } }
        .toc-header {
            font-weight: 700;
            text-transform: uppercase;
            letter-spacing: 0.6px;
            color: var(--text-muted);
            margin-bottom: 12px;
            font-size: 11px;
        }
        .toc-list { list-style: none; }
        .toc-list li { margin-bottom: 6px; }
        .toc-list a {
            color: var(--text-muted);
            text-decoration: none;
            display: block;
            line-height: 1.4;
            padding: 2px 0;
            transition: color 0.15s;
        }
        .toc-list a:hover, .toc-list a.toc-active { color: var(--accent); text-decoration: none; }
        .toc-list a.toc-active { font-weight: 600; }
        .toc-level-1 { font-weight: 600; color: var(--text-secondary); }
        .toc-level-2 { padding-left: 10px; }

        /* Typography & Elements */
        .doc-heading { color: var(--text-primary); font-weight: 700; letter-spacing: -0.4px; position: relative; scroll-margin-top: 70px; }
        .doc-h1 { font-size: 24px; margin-top: 48px; margin-bottom: 18px; padding-bottom: 8px; border-bottom: 1px solid var(--border-strong); }
        .doc-h2 { font-size: 19px; margin-top: 34px; margin-bottom: 14px; color: var(--accent); }
        .doc-h3 { font-size: 16px; margin-top: 24px; margin-bottom: 10px; }
        .doc-h4 { font-size: 14px; margin-top: 18px; margin-bottom: 8px; color: var(--text-secondary); }
        .heading-anchor { position: absolute; left: -18px; color: var(--text-muted); opacity: 0; text-decoration: none; font-weight: 400; }
        .doc-heading:hover .heading-anchor { opacity: 0.8; }
        p.doc-paragraph { margin-bottom: 16px; color: var(--text-secondary); }
        strong { color: var(--text-primary); font-weight: 600; }
        a { color: var(--accent); text-decoration: none; }
        a:hover { text-decoration: underline; }
        hr.doc-divider { border: 0; border-top: 1px solid var(--border-strong); margin: 36px 0; }
        ul.doc-list, ol.doc-list-ordered { margin-bottom: 18px; padding-left: 24px; color: var(--text-secondary); }
        ul.doc-list li, ol.doc-list-ordered li { margin-bottom: 6px; }

        /* Figures & Lightbox */
        .doc-figure {
            margin: 26px 0;
            background: var(--bg-secondary);
            border: 1px solid var(--border-strong);
            border-radius: 12px;
            overflow: hidden;
            box-shadow: 0 12px 30px -10px rgba(0, 0, 0, 0.45);
        }
        .figure-frame {
            position: relative;
            aspect-ratio: 16 / 9;
            background: var(--bg-primary);
            overflow: hidden;
        }
        .figure-frame img {
            width: 100%;
            height: 100%;
            object-fit: cover;
            display: block;
            cursor: zoom-in;
            transition: transform 0.25s ease;
        }
        .figure-frame:hover img { transform: scale(1.015); }
        .figure-zoom-hint {
            position: absolute;
            right: 12px;
            bottom: 12px;
            background: rgba(9, 13, 26, 0.8);
            color: #f8fafc;
            font-size: 11px;
            padding: 4px 10px;
            border-radius: 6px;
            border: 1px solid rgba(255,255,255,0.15);
            pointer-events: none;
        }
        .doc-figure figcaption {
            padding: 10px 16px;
            font-size: 12.5px;
            color: var(--text-muted);
            border-top: 1px solid var(--border);
            text-align: center;
        }
        .lightbox {
            display: none;
            position: fixed;
            inset: 0;
            background: rgba(5, 8, 18, 0.92);
            backdrop-filter: blur(8px);
            z-index: 1000;
            align-items: center;
            justify-content: center;
            flex-direction: column;
            padding: 24px;
        }
        .lightbox.open { display: flex; }
        .lightbox img {
            max-width: 94vw;
            max-height: 82vh;
            border-radius: 10px;
            border: 1px solid var(--border-strong);
            box-shadow: 0 25px 60px rgba(0,0,0,0.7);
        }
        #lightboxCaption {
            color: #cbd5e1;
            font-size: 13px;
            margin-top: 14px;
            text-align: center;
            max-width: 720px;
        }
        .lightbox-close {
            position: fixed;
            top: 20px;
            right: 24px;
            background: var(--bg-elevated);
            color: #fff;
            border: 1px solid var(--border-strong);
            width: 44px;
            height: 44px;
            border-radius: 50%;
            font-size: 24px;
            cursor: pointer;
        }

        /* Code Blocks */
        .code-container {
            background-color: var(--code-bg);
            border: 1px solid var(--border-strong);
            border-radius: 9px;
            margin: 20px 0;
            overflow: hidden;
        }
        .code-header {
            background-color: rgba(255, 255, 255, 0.03);
            border-bottom: 1px solid var(--border-strong);
            padding: 6px 14px;
            display: flex;
            justify-content: space-between;
            align-items: center;
            font-size: 11px;
            font-family: 'Fira Code', monospace;
            color: var(--text-muted);
            text-transform: uppercase;
            font-weight: 600;
        }
        .copy-btn {
            background: rgba(255, 255, 255, 0.06);
            border: 1px solid var(--border-strong);
            border-radius: 4px;
            color: var(--text-secondary);
            font-size: 11px;
            padding: 3px 10px;
            cursor: pointer;
        }
        .copy-btn:hover { background: var(--accent); color: #000; border-color: var(--accent); }
        pre { padding: 16px; overflow-x: auto; font-family: 'Fira Code', Consolas, Monaco, monospace; font-size: 13px; line-height: 1.6; color: #e2e8f0; }
        code { font-family: 'Fira Code', Consolas, Monaco, monospace; font-size: 13px; }
        p code, li code, td code {
            background-color: var(--bg-elevated);
            color: #fb7185;
            padding: 2px 6px;
            border-radius: 4px;
            font-size: 12.5px;
            border: 1px solid var(--border-strong);
        }

        /* Callouts */
        .callout { border-left: 4px solid; border-radius: 8px; padding: 16px 18px; margin: 22px 0; font-size: 14px; }
        .callout-header { display: flex; align-items: center; gap: 8px; font-weight: 700; margin-bottom: 8px; }
        .callout-warning { background-color: var(--callout-warn-bg); border-color: var(--callout-warn-border); }
        .callout-warning .callout-title { color: var(--callout-warn-border); }
        .callout-tip { background-color: var(--callout-tip-bg); border-color: var(--callout-tip-border); }
        .callout-tip .callout-title { color: var(--callout-tip-border); }
        .callout-important { background-color: var(--callout-imp-bg); border-color: var(--callout-imp-border); }
        .callout-important .callout-title { color: var(--callout-imp-border); }
        .callout-note { background-color: var(--callout-note-bg); border-color: var(--callout-note-border); }
        .callout-note .callout-title { color: var(--callout-note-border); }
        .callout-content p { margin-bottom: 6px; color: var(--text-secondary); }
        .callout-content p:last-child { margin-bottom: 0; }

        /* Tables */
        .table-responsive { overflow-x: auto; margin: 24px 0; border: 1px solid var(--border-strong); border-radius: 9px; }
        table.doc-table { width: 100%; border-collapse: collapse; font-size: 13.5px; text-align: left; }
        table.doc-table th { background-color: var(--bg-secondary); color: var(--text-primary); font-weight: 600; padding: 11px 14px; border-bottom: 1px solid var(--border-strong); }
        table.doc-table td { padding: 10px 14px; border-bottom: 1px solid var(--border); color: var(--text-secondary); line-height: 1.5; }
        table.doc-table tr:nth-child(even) { background-color: rgba(255, 255, 255, 0.015); }
        table.doc-table tr:hover { background-color: rgba(56, 189, 248, 0.04); }

        /* Math */
        .math-block { overflow-x: auto; padding: 14px 18px; background-color: var(--bg-secondary); border: 1px solid var(--border-strong); border-radius: 8px; margin: 20px 0; text-align: center; }
        .math-display { display: block; margin: 12px 0; overflow-x: auto; }

        /* Quiz Mode (Vol 09) */
        .quiz-toolbar {
            background: var(--bg-secondary);
            border: 1px solid var(--border-strong);
            border-radius: 10px;
            padding: 14px 16px;
            margin-bottom: 24px;
            display: flex;
            flex-wrap: wrap;
            gap: 12px;
            align-items: center;
            justify-content: space-between;
        }
        .quiz-toolbar-left { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; }
        .quiz-mode-toggle {
            background: var(--bg-elevated);
            border: 1px solid var(--border-strong);
            color: var(--text-primary);
            padding: 8px 14px;
            border-radius: 7px;
            font-size: 13px;
            font-weight: 600;
            cursor: pointer;
        }
        .quiz-mode-toggle.active {
            background: linear-gradient(135deg, rgba(56,189,248,0.22), rgba(168,85,247,0.22));
            border-color: var(--accent);
            color: var(--accent);
        }
        .quiz-count-badge { font-size: 12px; color: var(--text-muted); font-weight: 600; }
        .quiz-filter-input {
            flex: 1;
            min-width: 240px;
            padding: 8px 12px;
            background: var(--bg-primary);
            border: 1px solid var(--border-strong);
            border-radius: 7px;
            color: var(--text-primary);
            font-size: 13px;
            outline: none;
        }
        .quiz-filter-input:focus { border-color: var(--accent); }
        .quiz-reveal-btn {
            display: none;
            width: 100%;
            text-align: left;
            padding: 11px 16px;
            margin: 14px 0;
            background: var(--bg-elevated);
            border: 1px dashed var(--accent);
            color: var(--accent);
            border-radius: 8px;
            font-weight: 600;
            font-size: 13.5px;
            cursor: pointer;
        }
        body.quiz-mode-on .quiz-reveal-btn { display: block; }
        body.quiz-mode-on .quiz-answer-body { display: none; }
        body.quiz-mode-on .quiz-answer-wrap.revealed .quiz-answer-body { display: block; }

        /* Quick-Jump Modal (Ctrl+K) */
        .qk-modal {
            display: none;
            position: fixed;
            inset: 0;
            background: rgba(5, 8, 18, 0.78);
            backdrop-filter: blur(6px);
            z-index: 950;
            align-items: flex-start;
            justify-content: center;
            padding-top: 10vh;
        }
        .qk-modal.open { display: flex; }
        .qk-panel {
            width: 92%;
            max-width: 620px;
            background: var(--bg-secondary);
            border: 1px solid var(--border-strong);
            border-radius: 12px;
            overflow: hidden;
            box-shadow: 0 25px 50px rgba(0, 0, 0, 0.6);
        }
        .qk-input-wrap {
            padding: 14px 18px;
            border-bottom: 1px solid var(--border-strong);
            display: flex;
            align-items: center;
            gap: 10px;
        }
        .qk-input-wrap input {
            flex: 1;
            background: transparent;
            border: none;
            color: var(--text-primary);
            font-size: 15px;
            outline: none;
        }
        .qk-results {
            max-height: 55vh;
            overflow-y: auto;
            padding: 8px;
        }
        .qk-item {
            display: flex;
            justify-content: space-between;
            align-items: center;
            padding: 10px 12px;
            border-radius: 7px;
            color: var(--text-secondary);
            text-decoration: none;
            font-size: 13.5px;
        }
        .qk-item:hover { background: var(--bg-elevated); color: var(--accent); text-decoration: none; }
        .qk-item-tag { font-size: 11px; color: var(--text-muted); }

        /* Footer & Prev/Next Pager */
        .pager-grid {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 16px;
            margin-top: 48px;
        }
        .pager-card {
            background: var(--bg-secondary);
            border: 1px solid var(--border-strong);
            border-radius: 10px;
            padding: 16px 18px;
            display: flex;
            flex-direction: column;
            gap: 4px;
            text-decoration: none;
            transition: border-color 0.15s, transform 0.15s;
        }
        .pager-card:hover { border-color: var(--accent); transform: translateY(-2px); text-decoration: none; }
        .pager-next { text-align: right; }
        .pager-label { font-size: 11.5px; color: var(--text-muted); font-weight: 600; text-transform: uppercase; }
        .pager-title { font-size: 14.5px; color: var(--text-primary); font-weight: 700; }
        .doc-footer {
            margin-top: 28px;
            padding-top: 20px;
            border-top: 1px solid var(--border-strong);
            display: flex;
            justify-content: space-between;
            align-items: center;
            font-size: 13px;
            color: var(--text-muted);
        }

        /* Responsive Breakpoints */
        @media (max-width: 1024px) {
            .mobile-topbar { display: flex; }
            aside.sidebar { transform: translateX(-100%); }
            aside.sidebar.open { transform: translateX(0); }
            main.main-wrapper {
                margin-left: 0;
                padding: 76px 20px 64px 20px;
            }
            h1.doc-title { font-size: 26px; }
            .pager-grid { grid-template-columns: 1fr; }
        }
    </style>
</head>
<body id="top">
    <div id="readingProgress"></div>

    <!-- Mobile Header -->
    <header class="mobile-topbar">
        <button class="mobile-menu-btn" onclick="toggleMobileMenu()" aria-label="Menu">☰</button>
        <div class="mobile-brand">$(EscHtml $Title)</div>
        <button class="mobile-search-btn" onclick="openQuickJump()" aria-label="Search">🔍</button>
    </header>
    <div id="sidebarBackdrop" class="sidebar-backdrop" onclick="toggleMobileMenu()"></div>

    <!-- Left Navigation Sidebar -->
    <aside class="sidebar" id="mainSidebar">
        <div class="sidebar-header">
            <a href="../index.html" style="text-decoration:none; color:inherit;">
                <h2>⚡ Agentic AI Suite</h2>
                <p>Senior · Staff · Lead &larr; Home</p>
            </a>
        </div>
        <div class="sidebar-search">
            <button class="quick-jump-trigger" onclick="openQuickJump()">
                <span>🔍 Quick Jump...</span>
                <span class="kbd-hint">Ctrl+K</span>
            </button>
            <input type="text" id="searchInput" placeholder="Filter volumes..." onkeyup="filterNav()">
        </div>
        <nav class="nav-container">
            <ul class="nav-links">
                <li><a href="../index.html"><span class="nav-icon">🏠</span> <span class="nav-title">Home Portal</span></a></li>
            </ul>
            $($sidebarNav.ToString())
        </nav>
        <div class="sidebar-footer">
            <span id="sidebarProgressText">0/10 Done</span>
            <button class="theme-toggle" onclick="toggleTheme()">🌓 Theme</button>
        </div>
    </aside>

    <!-- Main Content -->
    <main class="main-wrapper">
        <article class="content-area">
            <div class="doc-header">
                <div class="doc-meta-row">
                    <div class="doc-subtitle">Senior / Staff / Lead Agentic AI Engineer Study Suite</div>
                    <div class="doc-badges">
                        <span class="meta-pill">⏱️ ~${readMins} min read</span>
                        <a class="meta-pill" href="../out/$docxFile">📄 Download .docx</a>
                        <button class="complete-btn" id="markCompleteBtn" onclick="toggleModuleComplete()">○ Mark Complete</button>
                    </div>
                </div>
                <h1 class="doc-title">$(EscHtml $Title)</h1>
            </div>

            $quizToolbar
            $($htmlBody.ToString())

            <div class="pager-grid">
                $prevHtml
                $nextHtml
            </div>

            <div class="doc-footer">
                <span>Agentic AI Mastery Suite · Production Engineering</span>
                <a href="#top">↑ Back to top</a>
            </div>
        </article>

        <aside class="toc-rail">
            $($inPageToc.ToString())
        </aside>
    </main>

    <!-- Lightbox Modal -->
    <div id="imgLightbox" class="lightbox" onclick="closeLightbox()">
        <button class="lightbox-close" onclick="closeLightbox()" aria-label="Close">&times;</button>
        <img id="lightboxImg" src="" alt="">
        <div id="lightboxCaption"></div>
    </div>

    <!-- Quick-Jump Modal -->
    <div id="quickJumpModal" class="qk-modal" onclick="if(event.target===this)closeQuickJump()">
        <div class="qk-panel">
            <div class="qk-input-wrap">
                <span>🔍</span>
                <input type="text" id="qkInput" placeholder="Jump to any volume or heading on this page..." oninput="renderQuickJump()">
                <span class="kbd-hint">ESC</span>
            </div>
            <div class="qk-results" id="qkResults"></div>
        </div>
    </div>

    <script defer src="https://cdn.jsdelivr.net/npm/katex@0.16.9/dist/katex.min.js"></script>
    <script defer src="https://cdn.jsdelivr.net/npm/katex@0.16.9/dist/contrib/auto-render.min.js"></script>
    <script defer src="https://cdnjs.cloudflare.com/ajax/libs/prism/1.29.0/prism.min.js" data-manual></script>
    <script defer src="https://cdnjs.cloudflare.com/ajax/libs/prism/1.29.0/components/prism-python.min.js"></script>
    <script defer src="https://cdnjs.cloudflare.com/ajax/libs/prism/1.29.0/components/prism-json.min.js"></script>
    <script defer src="https://cdnjs.cloudflare.com/ajax/libs/prism/1.29.0/components/prism-bash.min.js"></script>
    <script defer src="https://cdnjs.cloudflare.com/ajax/libs/prism/1.29.0/components/prism-sql.min.js"></script>

    <script>
        const CURRENT_DOC_ID = "$CurrentDoc";
        const PAGE_HEADINGS = $tocJson;
        const ALL_VOLUMES = [
            { title: "Home Portal Dashboard", url: "../index.html", tag: "Portal" },
            { title: "00. Market Analysis & Syllabus", url: "00_Agentic_AI_Job_Market_Analysis_and_Master_Syllabus.html", tag: "Volume" },
            { title: "01. Foundations & Architectures", url: "01_Agent_Foundations_and_Cognitive_Architectures.html", tag: "Volume" },
            { title: "02. Tool Use, MCP & Protocols", url: "02_Tool_Use_Function_Calling_and_Protocols.html", tag: "Volume" },
            { title: "03. Memory & Agentic RAG", url: "03_Memory_Context_Engineering_and_Agentic_RAG.html", tag: "Volume" },
            { title: "04. Multi-Agent Orchestration", url: "04_Multi_Agent_Systems_and_Orchestration.html", tag: "Volume" },
            { title: "05. Evals & Observability", url: "05_Evaluation_Observability_and_Reliability.html", tag: "Volume" },
            { title: "06. Security & Governance", url: "06_Security_Guardrails_and_Enterprise_Governance.html", tag: "Volume" },
            { title: "07. Production & LLMOps", url: "07_Production_Architecture_Deployment_and_LLMOps.html", tag: "Volume" },
            { title: "08. System Design Case Studies", url: "08_System_Design_Blueprints_and_Case_Studies.html", tag: "Volume" },
            { title: "09. Hard Question Bank (120 Qs)", url: "09_Agentic_AI_Hard_Question_Bank_and_Solutions.html", tag: "Volume" }
        ];

        document.addEventListener("DOMContentLoaded", function() {
            syncProgressUI();

            // Lazy KaTeX & Prism rendering via IntersectionObserver
            const katexOpts = {
                delimiters: [
                    {left: '$$', right: '$$', display: true},
                    {left: '$', right: '$', display: false},
                    {left: '\\(', right: '\\)', display: false},
                    {left: '\\[', right: '\\]', display: true}
                ],
                throwOnError: false
            };
            const mathEls = document.querySelectorAll('.math-block, .math-display, .math-inline');
            const codeEls = document.querySelectorAll('pre code[class*="language-"]');

            if ('IntersectionObserver' in window) {
                const lazyObs = new IntersectionObserver((entries, obs) => {
                    entries.forEach(entry => {
                        if (!entry.isIntersecting) return;
                        const el = entry.target;
                        if (el.tagName === 'CODE') {
                            if (!el.dataset.prismDone && typeof Prism !== 'undefined' && !el.classList.contains('language-text')) {
                                el.dataset.prismDone = '1';
                                Prism.highlightElement(el);
                            }
                        } else {
                            if (!el.dataset.mathDone && typeof renderMathInElement !== 'undefined') {
                                el.dataset.mathDone = '1';
                                renderMathInElement(el, katexOpts);
                            }
                        }
                        obs.unobserve(el);
                    });
                }, { rootMargin: '500px 0px' });

                mathEls.forEach(el => lazyObs.observe(el));
                codeEls.forEach(el => { if (!el.classList.contains('language-text')) lazyObs.observe(el); });

                // Scroll-Spy for Right-Rail TOC
                const tocLinks = document.querySelectorAll('.toc-list a[data-toc-id]');
                const tocMap = {};
                tocLinks.forEach(a => { tocMap[a.dataset.tocId] = a; });
                const spyObs = new IntersectionObserver((entries) => {
                    entries.forEach(entry => {
                        if (entry.isIntersecting) {
                            tocLinks.forEach(l => l.classList.remove('toc-active'));
                            const active = tocMap[entry.target.id];
                            if (active) active.classList.add('toc-active');
                        }
                    });
                }, { rootMargin: '-80px 0px -75% 0px' });
                document.querySelectorAll('.doc-h1, .doc-h2').forEach(h => spyObs.observe(h));
            }

            // Reading Progress Bar (rAF throttled)
            const progBar = document.getElementById('readingProgress');
            let ticking = false;
            window.addEventListener('scroll', () => {
                if (!ticking) {
                    window.requestAnimationFrame(() => {
                        const docH = document.documentElement.scrollHeight - window.innerHeight;
                        const pct = docH > 0 ? Math.min(1, Math.max(0, window.scrollY / docH)) : 0;
                        progBar.style.transform = 'scaleX(' + pct + ')';
                        ticking = false;
                    });
                    ticking = true;
                }
            }, { passive: true });
        });

        // Progress Tracker
        function getCompletedSet() {
            try { return new Set(JSON.parse(localStorage.getItem('agentic_study_progress') || '[]')); }
            catch { return new Set(); }
        }
        function toggleModuleComplete() {
            const done = getCompletedSet();
            if (done.has(CURRENT_DOC_ID)) done.delete(CURRENT_DOC_ID);
            else done.add(CURRENT_DOC_ID);
            localStorage.setItem('agentic_study_progress', JSON.stringify([...done]));
            syncProgressUI();
        }
        function syncProgressUI() {
            const done = getCompletedSet();
            const btn = document.getElementById('markCompleteBtn');
            if (btn) {
                if (done.has(CURRENT_DOC_ID)) {
                    btn.classList.add('is-done');
                    btn.textContent = '✓ Completed';
                } else {
                    btn.classList.remove('is-done');
                    btn.textContent = '○ Mark Complete';
                }
            }
            document.querySelectorAll('#volumeNavList li[data-doc-id]').forEach(li => {
                li.classList.toggle('completed', done.has(li.dataset.docId));
            });
            const txt = document.getElementById('sidebarProgressText');
            if (txt) txt.textContent = done.size + '/10 Done';
        }

        // Mobile Drawer
        function toggleMobileMenu() {
            document.getElementById('mainSidebar').classList.toggle('open');
            document.getElementById('sidebarBackdrop').classList.toggle('open');
        }

        // Lightbox
        function openLightbox(img) {
            document.getElementById('lightboxImg').src = img.src;
            document.getElementById('lightboxCaption').textContent = img.alt || '';
            document.getElementById('imgLightbox').classList.add('open');
        }
        function closeLightbox() {
            document.getElementById('imgLightbox').classList.remove('open');
        }

        // Quick-Jump Modal
        function openQuickJump() {
            const modal = document.getElementById('quickJumpModal');
            modal.classList.add('open');
            const inp = document.getElementById('qkInput');
            inp.value = '';
            renderQuickJump();
            setTimeout(() => inp.focus(), 40);
        }
        function closeQuickJump() {
            document.getElementById('quickJumpModal').classList.remove('open');
        }
        function renderQuickJump() {
            const q = document.getElementById('qkInput').value.toLowerCase().trim();
            const resEl = document.getElementById('qkResults');
            const items = [];
            PAGE_HEADINGS.forEach(h => {
                if (!q || h.title.toLowerCase().includes(q)) items.push({ title: h.title, url: '#' + h.id, tag: 'On This Page' });
            });
            ALL_VOLUMES.forEach(v => {
                if (!q || v.title.toLowerCase().includes(q)) items.push(v);
            });
            resEl.innerHTML = items.slice(0, 25).map(it =>
                '<a class="qk-item" href="' + it.url + '" onclick="closeQuickJump()"><span>' + it.title.replace(/</g,'&lt;') + '</span><span class="qk-item-tag">' + it.tag + '</span></a>'
            ).join('') || '<div class="qk-item"><span>No matches found</span></div>';
        }
        document.addEventListener('keydown', (e) => {
            if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); openQuickJump(); }
            else if (e.key === 'Escape') { closeQuickJump(); closeLightbox(); }
        });

        // Copy Code
        function copyCode(button) {
            const pre = button.parentElement.nextElementSibling;
            const code = pre.querySelector('code').innerText;
            navigator.clipboard.writeText(code).then(() => {
                const orig = button.innerText;
                button.innerText = 'Copied!';
                button.style.background = '#10b981';
                button.style.color = '#fff';
                setTimeout(() => { button.innerText = orig; button.style.background = ''; button.style.color = ''; }, 1800);
            });
        }

        // Sidebar Filter
        function filterNav() {
            const filter = document.getElementById('searchInput').value.toLowerCase();
            document.querySelectorAll('#volumeNavList li').forEach(li => {
                li.style.display = li.innerText.toLowerCase().includes(filter) ? '' : 'none';
            });
        }

        // Vol 09 Quiz Mode & Question Filter
        function toggleQuizMode() {
            document.body.classList.toggle('quiz-mode-on');
            const btn = document.getElementById('quizModeBtn');
            const isOn = document.body.classList.contains('quiz-mode-on');
            btn.classList.toggle('active', isOn);
            btn.textContent = isOn ? '🎯 Quiz Mode: ON (Answers Hidden)' : '🎯 Quiz Mode: OFF (Show All Answers)';
        }
        function toggleQuizAnswer(btn) {
            const wrap = btn.parentElement;
            const revealed = wrap.classList.toggle('revealed');
            btn.textContent = revealed ? '🙈 Hide Model Answer' : '👁️ Reveal Staff-Level Model Answer';
        }
        function filterQuestions() {
            const q = document.getElementById('quizSearchInput').value.toLowerCase().trim();
            let shown = 0;
            document.querySelectorAll('.question-card').forEach(card => {
                const match = !q || card.innerText.toLowerCase().includes(q);
                card.style.display = match ? '' : 'none';
                if (match) shown++;
            });
            document.getElementById('quizCountBadge').textContent = shown + ' Questions Shown';
        }

        // Theme Toggle
        function toggleTheme() {
            document.body.classList.toggle('light-theme');
            localStorage.setItem('agentic_study_theme', document.body.classList.contains('light-theme') ? 'light' : 'dark');
        }
        if (localStorage.getItem('agentic_study_theme') === 'light') {
            document.body.classList.add('light-theme');
        }
    </script>
</body>
</html>
"@

$dir = Split-Path -Parent $OutputPath
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
[System.IO.File]::WriteAllText($OutputPath, $fullHtml, [System.Text.Encoding]::UTF8)
Write-Output "OK: $OutputPath"
