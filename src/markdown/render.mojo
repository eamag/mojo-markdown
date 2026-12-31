"""HTML renderer: walks the block tree and emits HTML.

Output conventions follow the CommonMark reference renderer: one block
element per line, tight list items render their paragraphs inline, and
code/text content is entity-escaped.

GFM extensions supported by the renderer:

- GFM tables (`B_TABLE`/`B_ROW`/`B_CELL`) with column alignment attributes.
- GFM task-list checkboxes on list items.
- GitHub/Obsidian-style alert blocks: a blockquote whose first paragraph
  opens with `[!type]` renders as a `markdown-alert` div.
- GitHub-style heading ids (`id="some-heading"`, deduplicated) so TOC
  generation and anchor links work without comrak.
- Footnotes: `[^label]` references and `[^label]: body` definitions
  numbered by first reference and collected into a trailing section.
"""

from markdown.block import (
    B_BREAK,
    B_CODE,
    B_HEADING,
    B_HTML,
    B_ITEM,
    B_LIST,
    B_PARAGRAPH,
    B_QUOTE,
    B_TABLE,
    TASK_CHECKED,
    TASK_UNCHECKED,
    BlockTree,
    _contains_lower,
    _html_block_type,
    _open_fence,
    _is_close_fence,
    parse_blocks,
)
from markdown.common import (
    BANG,
    LBRACKET,
    NEWLINE,
    RBRACKET,
    SPACE,
    TAB,
    UNDERSCORE,
    DASH,
    AMP,
    MarkdownOptions,
    _FootnoteState,
    byte_char,
    escape_html,
    resolve_refs,
    sub_string,
    to_lower_byte,
)
from markdown.inline import render_inlines, _strip_tags


def heading_slug(text: String) -> String:
    """GitHub-style anchor slug from plain/stripped heading text."""
    var normalized = text.lower()
    var bytes = normalized.as_bytes()
    var slug = String()
    var k = 0
    while k < len(bytes):
        var b = bytes[k]
        if (
            (b >= 0x41 and b <= 0x5A)
            or (b >= 0x61 and b <= 0x7A)
            or (b >= 0x30 and b <= 0x39)
            or b == UNDERSCORE
            or b == DASH
        ):
            slug += byte_char(b)
            k += 1
        elif b == SPACE:
            slug += "-"
            k += 1
        elif b == AMP:
            # Inline rendering entity-escapes punctuation such as `&`; it
            # contributes no slug characters. Named entities that resolve to
            # letters have already been decoded by the inline parser.
            var end = k + 1
            while end < len(bytes) and bytes[end] != 0x3B:
                end += 1
            if end < len(bytes):
                k = end + 1
            else:
                k += 1
        elif b >= 0x80:
            var width = 1
            if b >= 0xF0:
                width = 4
            elif b >= 0xE0:
                width = 3
            elif b >= 0xC0:
                width = 2
            slug += sub_string(normalized, k, k + width)
            k += width
        else:
            k += 1
    if slug.byte_length() == 0:
        slug = String("section")
    return slug^


def _heading_slug(text: String, mut used: Dict[String, Int]) raises -> String:
    """GitHub-style anchor from rendered heading text, with deduplication."""
    var slug = heading_slug(text)
    var result = slug
    while result in used:
        var n = 1
        if slug in used:
            n = used[slug]
        result = slug + "-" + String(n)
        used[slug] = n + 1
    used[result] = 1
    return result^


def _align_attr(align: String) -> String:
    """GFM reference-renderer `align` attribute for a table cell."""
    if align == "left" or align == "center" or align == "right":
        return ' align="' + align + '"'
    return ""


def _render_cell(
    tree: BlockTree,
    cell_idx: Int,
    tag: String,
    mut footnotes: _FootnoteState,
    opts: MarkdownOptions,
) raises -> String:
    return (
        String("<")
        + tag
        + _align_attr(tree.nodes[cell_idx].info)
        + ">"
        + render_inlines(tree.nodes[cell_idx].text, tree.refs, footnotes, opts)
        + "</"
        + tag
        + ">\n"
    )


def _render_table(
    tree: BlockTree,
    idx: Int,
    mut footnotes: _FootnoteState,
    opts: MarkdownOptions,
) raises -> String:
    var n_rows = len(tree.nodes[idx].children)
    if n_rows == 0:
        return String("")
    var out = String("<table>\n<thead>\n<tr>\n")
    var head_row = tree.nodes[idx].children[0]
    var n_head = len(tree.nodes[head_row].children)
    for c in range(n_head):
        out += _render_cell(
            tree,
            tree.nodes[head_row].children[c],
            String("th"),
            footnotes,
            opts,
        )
    out += "</tr>\n</thead>\n"
    if n_rows > 1:
        out += "<tbody>\n"
        for r in range(1, n_rows):
            out += "<tr>\n"
            var row_idx = tree.nodes[idx].children[r]
            var n_cells = len(tree.nodes[row_idx].children)
            for c in range(n_head):
                if c < n_cells:
                    out += _render_cell(
                        tree,
                        tree.nodes[row_idx].children[c],
                        String("td"),
                        footnotes,
                        opts,
                    )
                else:
                    var head_cell = tree.nodes[head_row].children[c]
                    out += (
                        String("<td")
                        + _align_attr(tree.nodes[head_cell].info)
                        + "></td>\n"
                    )
            out += "</tr>\n"
        out += "</tbody>\n"
    out += "</table>\n"
    return out^


comptime _ALERT_TYPES: StaticString = " note tip important warning caution "


def _alert_type(tree: BlockTree, idx: Int) -> String:
    """The alert type when the quote opens with `[!type]`, else ""."""
    if len(tree.nodes[idx].children) == 0:
        return String("")
    var first = tree.nodes[idx].children[0]
    if tree.nodes[first].kind != B_PARAGRAPH:
        return String("")
    var text = tree.nodes[first].text
    var tb = text.as_bytes()
    if len(tb) < 4 or tb[0] != LBRACKET or tb[1] != BANG:
        return String("")
    var close = -1
    var limit = len(tb)
    if limit > 20:
        limit = 20
    for k in range(2, limit):
        if tb[k] == RBRACKET:
            close = k
            break
    if close < 0:
        return String("")
    if close + 1 < len(tb) and (
        tb[close + 1] != SPACE and tb[close + 1] != NEWLINE
    ):
        return String("")
    var token = String()
    for k in range(2, close):
        var b = tb[k]
        if not ((b >= 0x41 and b <= 0x5A) or (b >= 0x61 and b <= 0x7A)):
            return String("")
        token += byte_char(to_lower_byte(b))
    if _ALERT_TYPES.find(" " + token + " ").or_else(-1) < 0:
        return String("")
    return token^


def _alert_title(alert_type: String) -> String:
    """Capitalize the first letter only, as comrak does (Note/Tip/...)."""
    var bytes = alert_type.as_bytes()
    var title = String()
    for k in range(len(bytes)):
        var b = bytes[k]
        if k == 0 and b >= 0x61 and b <= 0x7A:
            b -= 0x20
        elif k > 0 and b >= 0x41 and b <= 0x5A:
            b += 0x20
        title += byte_char(b)
    return title^


def _strip_leading_ws(s: String) -> String:
    var bytes = s.as_bytes()
    var i = 0
    while i < len(bytes) and (bytes[i] == SPACE or bytes[i] == NEWLINE):
        i += 1
    return sub_string(s, i, len(bytes))


def _render_alert(
    tree: BlockTree,
    idx: Int,
    alert_type: String,
    mut used_ids: Dict[String, Int],
    mut footnotes: _FootnoteState,
    opts: MarkdownOptions,
) raises -> String:
    var text = tree.nodes[tree.nodes[idx].children[0]].text
    var marker_end = text.find("]").or_else(-1) + 1
    var rest = _strip_leading_ws(
        sub_string(text, marker_end, text.byte_length())
    )
    var out = String('<div class="markdown-alert markdown-alert-')
    out += alert_type
    out += '">\n'
    out += '<p class="markdown-alert-title">' + _alert_title(alert_type)
    out += "</p>\n"
    if rest.byte_length() > 0:
        out += (
            "<p>" + render_inlines(rest, tree.refs, footnotes, opts) + "</p>\n"
        )
    for k in range(1, len(tree.nodes[idx].children)):
        out += _render_block(
            tree,
            tree.nodes[idx].children[k],
            False,
            used_ids,
            footnotes,
            opts,
        )
    out += "</div>\n"
    return out^


def _render_item(
    tree: BlockTree,
    idx: Int,
    tight: Bool,
    mut used_ids: Dict[String, Int],
    mut footnotes: _FootnoteState,
    opts: MarkdownOptions,
) raises -> String:
    # Task-list state rides on the item's `level` field (set by the parser).
    var checkbox = String()
    if tree.nodes[idx].level == TASK_UNCHECKED:
        checkbox = String('<input type="checkbox" disabled="" /> ')
    elif tree.nodes[idx].level == TASK_CHECKED:
        checkbox = String('<input type="checkbox" checked="" disabled="" /> ')
    var body = String()
    for k in range(len(tree.nodes[idx].children)):
        var child = tree.nodes[idx].children[k]
        if tight and tree.nodes[child].kind == B_PARAGRAPH:
            if k == 0:
                body += checkbox
            body += render_inlines(
                tree.nodes[child].text, tree.refs, footnotes, opts
            )
        else:
            if not body.endswith("\n"):
                body += "\n"
            var rendered = _render_block(
                tree, child, tight, used_ids, footnotes, opts
            )
            if k == 0 and checkbox != "":
                if rendered.startswith("<p>"):
                    rendered = (
                        String("<p>") + checkbox + String(rendered[byte=3:])
                    )
                else:
                    var tmp = checkbox + rendered
                    rendered = tmp^
            body += rendered
    return String("<li>") + body + "</li>\n"


def _render_block(
    tree: BlockTree,
    idx: Int,
    tight: Bool,
    mut used_ids: Dict[String, Int],
    mut footnotes: _FootnoteState,
    opts: MarkdownOptions,
) raises -> String:
    var kind = tree.nodes[idx].kind
    if kind == B_PARAGRAPH:
        if tight:
            return render_inlines(
                tree.nodes[idx].text, tree.refs, footnotes, opts
            )
        return (
            String("<p>")
            + render_inlines(tree.nodes[idx].text, tree.refs, footnotes, opts)
            + "</p>\n"
        )
    if kind == B_HEADING:
        var level = String(tree.nodes[idx].level)
        if not opts.heading_ids:
            return (
                String("<h")
                + level
                + ">"
                + render_inlines(
                    tree.nodes[idx].text,
                    tree.refs,
                    footnotes,
                    opts,
                )
                + "</h"
                + level
                + ">\n"
            )
        var rendered = render_inlines(
            tree.nodes[idx].text, tree.refs, footnotes, opts
        )
        var id = _heading_slug(_strip_tags(rendered), used_ids)
        return (
            String("<h")
            + level
            + ' id="'
            + escape_html(id)
            + '">'
            + rendered
            + "</h"
            + level
            + ">\n"
        )
    if kind == B_CODE:
        var out = String("<pre><code")
        var info = tree.nodes[idx].info
        if info.byte_length() > 0:
            var ib = info.as_bytes()
            var word_end = 0
            while (
                word_end < len(ib)
                and ib[word_end] != SPACE
                and (ib[word_end] != TAB)
            ):
                word_end += 1
            out += ' class="language-'
            out += escape_html(resolve_refs(sub_string(info, 0, word_end)))
            out += '"'
        out += ">"
        out += escape_html(tree.nodes[idx].text)
        out += "</code></pre>\n"
        return out^
    if kind == B_HTML:
        if opts.allow_raw_html:
            return tree.nodes[idx].text.copy()
        return escape_html(tree.nodes[idx].text)
    if kind == B_BREAK:
        return String("<hr />\n")
    if kind == B_QUOTE:
        var alert = String()
        if opts.alerts:
            alert = _alert_type(tree, idx)
        if alert != "":
            return _render_alert(tree, idx, alert, used_ids, footnotes, opts)
        return (
            String("<blockquote>\n")
            + _render_children(tree, idx, False, used_ids, footnotes, opts)
            + "</blockquote>\n"
        )
    if kind == B_LIST:
        var items = String()
        for k in range(len(tree.nodes[idx].children)):
            items += _render_item(
                tree,
                tree.nodes[idx].children[k],
                tree.nodes[idx].tight,
                used_ids,
                footnotes,
                opts,
            )
        if tree.nodes[idx].ordered:
            var open_tag = String("<ol>\n")
            if tree.nodes[idx].level != 1:
                open_tag = (
                    String('<ol start="')
                    + String(tree.nodes[idx].level)
                    + '">\n'
                )
            return open_tag + items + "</ol>\n"
        return String("<ul>\n") + items + "</ul>\n"
    if kind == B_ITEM:
        return _render_item(tree, idx, tight, used_ids, footnotes, opts)
    if kind == B_TABLE:
        return _render_table(tree, idx, footnotes, opts)
    return _render_children(tree, idx, False, used_ids, footnotes, opts)


def _render_children(
    tree: BlockTree,
    idx: Int,
    tight: Bool,
    mut used_ids: Dict[String, Int],
    mut footnotes: _FootnoteState,
    opts: MarkdownOptions,
) raises -> String:
    var out = String()
    for k in range(len(tree.nodes[idx].children)):
        out += _render_block(
            tree,
            tree.nodes[idx].children[k],
            tight,
            used_ids,
            footnotes,
            opts,
        )
    return out^


# --- Footnotes ---------------------------------------------------------


def _indent_of(line: String) -> Int:
    """Leading indentation in columns, expanding tabs to 4-column stops."""
    var bytes = line.as_bytes()
    var i = 0
    var col = 0
    while i < len(bytes):
        if bytes[i] == SPACE:
            col += 1
        elif bytes[i] == TAB:
            col += 4 - (col % 4)
        else:
            break
        i += 1
    return col


def _strip_indent_cols(line: String, cols: Int) -> String:
    """Remove up to `cols` columns of leading spaces/tabs from `line`."""
    var bytes = line.as_bytes()
    var i = 0
    var col = 0
    while i < len(bytes) and col < cols:
        if bytes[i] == SPACE:
            col += 1
            i += 1
        elif bytes[i] == TAB:
            var next_col = col + 4 - (col % 4)
            i += 1
            if next_col > cols:
                var pad = String()
                for _ in range(next_col - cols):
                    pad += " "
                return pad + sub_string(line, i, len(bytes))
            col = next_col
        else:
            break
    return sub_string(line, i, len(bytes))


def _normalize_newlines(source: String) -> String:
    """Normalize CRLF and lone CR line endings to LF."""
    var bytes = source.as_bytes()
    var n = len(bytes)
    var has_cr = False
    for k in range(n):
        if bytes[k] == 0x0D:
            has_cr = True
            break
    if not has_cr:
        return source.copy()
    var out = String()
    var run = 0
    var k = 0
    while k < n:
        if bytes[k] == 0x0D:
            if k > run:
                out += String(StringSpan(unsafe_from_utf8=bytes[run:k]))
            out += "\n"
            if k + 1 < n and bytes[k + 1] == NEWLINE:
                k += 2
            else:
                k += 1
            run = k
        else:
            k += 1
    if n > run:
        out += String(StringSpan(unsafe_from_utf8=bytes[run:n]))
    return out^


def _footnote_def_label(line: String) -> String:
    """The label when `line` opens a footnote definition, else ""."""
    if _indent_of(line) > 3:
        return String("")
    var indent = 0
    var lb = line.as_bytes()
    while indent < len(lb) and lb[indent] == SPACE:
        indent += 1
    var rest = sub_string(line, indent, line.byte_length())
    var rb = rest.as_bytes()
    if len(rb) < 5 or rb[0] != LBRACKET:
        return String("")
    # rb[1] must be '^' (0x5E).
    if rb[1] != 0x5E:
        return String("")
    var close = -1
    for k in range(2, len(rb)):
        if rb[k] == RBRACKET:
            close = k
            break
    if close < 2 or close + 1 >= len(rb):
        return String("")
    if rb[close + 1] != 0x3A:
        return String("")
    return sub_string(rest, 2, close)


def _extract_footnote_defs(
    source: String, mut bodies: Dict[String, String]
) raises -> String:
    """Remove `[^label]: body` definitions from the source, capturing their
    bodies in `bodies`. Continuation lines are indented four spaces (blank
    lines inside a definition are kept only when followed by an indented
    line)."""
    var normalized = _normalize_newlines(source)
    var raw_lines = normalized.split("\n")
    var lines = List[String]()
    for k in range(len(raw_lines)):
        lines.append(String(raw_lines[k]))
    var out_lines = List[String]()
    var in_fence = False
    var fence_ch = UInt8(0)
    var fence_len = 0
    var html_type = 0
    var prev_blank = True
    var in_indented = False
    var i = 0
    while i < len(lines):
        var line = lines[i]
        var is_blank = line.strip() == ""
        if in_fence:
            if _is_close_fence(line, fence_ch, fence_len):
                in_fence = False
            out_lines.append(line.copy())
            prev_blank = is_blank
            i += 1
            continue
        if html_type > 0:
            if (html_type == 6 or html_type == 7) and is_blank:
                html_type = 0
            else:
                out_lines.append(line.copy())
                var done = False
                if html_type == 1:
                    done = (
                        _contains_lower(line, String("</script>"))
                        or _contains_lower(line, String("</pre>"))
                        or _contains_lower(line, String("</style>"))
                        or _contains_lower(line, String("</textarea>"))
                    )
                elif html_type == 2:
                    done = line.find("-->").or_else(-1) >= 0
                elif html_type == 3:
                    done = line.find("?>").or_else(-1) >= 0
                elif html_type == 4:
                    done = line.find(">").or_else(-1) >= 0
                elif html_type == 5:
                    done = line.find("]]>").or_else(-1) >= 0
                if done:
                    html_type = 0
                prev_blank = is_blank
                i += 1
                continue
        if in_indented:
            if is_blank or _indent_of(line) >= 4:
                out_lines.append(line.copy())
                prev_blank = is_blank
                i += 1
                continue
            in_indented = False
        if prev_blank and not is_blank and _indent_of(line) >= 4:
            in_indented = True
            out_lines.append(line.copy())
            prev_blank = False
            i += 1
            continue
        var fence = _open_fence(line)
        if fence.found:
            in_fence = True
            fence_ch = fence.ch
            fence_len = fence.length
            out_lines.append(line.copy())
            prev_blank = False
            i += 1
            continue
        var starts_html = _html_block_type(line)
        if starts_html > 0:
            html_type = starts_html
            # Re-enter the loop through the HTML-state branch so a closing
            # marker on the opening line is handled consistently.
            continue
        var label = _footnote_def_label(line)
        if label == "":
            out_lines.append(line.copy())
            prev_blank = is_blank
            i += 1
            continue
        var lb = line.as_bytes()
        var lead_spaces = 0
        while lead_spaces < len(lb) and lb[lead_spaces] == SPACE:
            lead_spaces += 1
        var colon = lead_spaces + 3 + label.byte_length()
        var content = _strip_leading_ws(
            sub_string(line, colon + 1, line.byte_length())
        )
        i += 1
        while i < len(lines):
            var nxt = lines[i]
            if nxt.strip() == "":
                var peek = i + 1
                while peek < len(lines) and lines[peek].strip() == "":
                    peek += 1
                if peek < len(lines) and _indent_of(lines[peek]) >= 4:
                    content += "\n"
                    i += 1
                    continue
                break
            if _indent_of(nxt) >= 4:
                content += "\n" + _strip_indent_cols(nxt, 4)
                i += 1
                continue
            break
        if not (label in bodies):
            bodies[label] = content^
        prev_blank = True
    var joined = String()
    for k in range(len(out_lines)):
        if k > 0:
            joined += "\n"
        joined += out_lines[k]
    return joined^


def _render_footnotes_section(
    footnotes: _FootnoteState,
    mut used_ids: Dict[String, Int],
    opts: MarkdownOptions,
) raises -> String:
    var out = String(
        '<section class="footnotes" data-footnotes>\n<ol'
        ' class="footnotes-list">\n'
    )
    for k in range(len(footnotes.order)):
        var num = k + 1
        var label = footnotes.order[k]
        var sub = parse_blocks(footnotes.bodies[label], opts)
        var empty_footnotes = _FootnoteState.empty()
        var inner = _render_children(
            sub, sub.root, False, used_ids, empty_footnotes, opts
        )
        var backrefs = String()
        var count = footnotes.ref_counts[label]
        for occurrence in range(1, count + 1):
            backrefs += ' <a href="#fnref-' + String(num)
            if occurrence > 1:
                backrefs += "-" + String(occurrence)
            backrefs += (
                '" class="footnote-backref" data-footnote-backref>&#8617;</a>'
            )
        var p = inner.rfind("</p>").or_else(-1)
        if p >= 0:
            inner = (
                String(inner[byte=0:p])
                + backrefs
                + String("</p>")
                + String(inner[byte = p + 4 :])
            )
        else:
            inner += "\n<p>" + backrefs + "</p>\n"
        out += '<li id="fn-' + String(num) + '">\n' + inner + "</li>\n"
    out += "</ol>\n</section>\n"
    return out^


def render_html(source: String) raises -> String:
    """Render CommonMark source to HTML with extensions disabled."""
    return render_html(source, MarkdownOptions())


def render_html(source: String, opts: MarkdownOptions) raises -> String:
    """Render Markdown with explicitly enabled extensions."""
    var footnotes = _FootnoteState.empty()
    var cleaned = source.copy()
    if opts.footnotes:
        cleaned = _extract_footnote_defs(source, footnotes.bodies)
    var tree = parse_blocks(cleaned, opts)
    var used_ids = Dict[String, Int]()
    var body = _render_children(
        tree, tree.root, False, used_ids, footnotes, opts
    )
    if len(footnotes.order) > 0:
        body += _render_footnotes_section(footnotes, used_ids, opts)
    return body
