"""Tests for GFM extensions:
tables, task lists, strikethrough, footnotes, alerts, heading ids."""

from std.testing import assert_equal, TestSuite
from markdown import (
    B_TABLE,
    MarkdownOptions,
    heading_slug,
    parse_blocks,
    render_html,
    render_inlines,
)


def assert_contains(haystack: String, needle: String) raises:
    if haystack.find(needle).or_else(-1) < 0:
        raise Error("expected to find:\n" + needle + "\nin:\n" + haystack)


def assert_not_contains(haystack: String, needle: String) raises:
    if haystack.find(needle).or_else(-1) >= 0:
        raise Error("expected NOT to find:\n" + needle + "\nin:\n" + haystack)


def render_gfm(source: String) raises -> String:
    return render_html(source, MarkdownOptions.gfm())


def render_footnotes(source: String) raises -> String:
    return render_html(source, MarkdownOptions(footnotes=True))


def render_alerts(source: String) raises -> String:
    return render_html(source, MarkdownOptions(alerts=True))


def render_heading_ids(source: String) raises -> String:
    return render_html(source, MarkdownOptions(heading_ids=True))


def render_autolinks(source: String) raises -> String:
    return render_html(source, MarkdownOptions(extended_autolinks=True))


def test_table_basic() raises:
    assert_equal(
        render_gfm("| a | b |\n| --- | --- |\n| 1 | 2 |"),
        (
            "<table>\n<thead>\n<tr>\n<th>a</th>\n<th>b</th>\n</tr>\n</thead>"
            "\n<tbody>\n<tr>\n<td>1</td>\n<td>2</td>\n</tr>\n</tbody>\n</table>\n"
        ),
    )


def test_table_interrupts_paragraph() raises:
    assert_equal(
        render_gfm("text before\n| a |\n| - |\n| 1 |"),
        (
            "<p>text"
            " before</p>\n<table>\n<thead>\n<tr>\n<th>a</th>\n</tr>\n</thead>"
            "\n<tbody>\n<tr>\n<td>1</td>\n</tr>\n</tbody>\n</table>\n"
        ),
    )


def test_table_alignment() raises:
    var html = render_gfm(
        "| l | c | r | n |\n| :- | :-: | -: | - |\n| 1 | 2 | 3 | 4 |"
    )
    assert_contains(html, '<th align="left">l</th>')
    assert_contains(html, '<th align="center">c</th>')
    assert_contains(html, '<th align="right">r</th>')
    assert_contains(html, "<th>n</th>")
    assert_contains(html, '<td align="right">3</td>')


def test_table_inline_formatting() raises:
    assert_contains(
        render_gfm("| x |\n| --- |\n| **bold** and `code` |"),
        "<td><strong>bold</strong> and <code>code</code></td>",
    )


def test_table_escaped_pipe() raises:
    assert_contains(
        render_gfm("| a |\n| --- |\n| x \\| y |"),
        "<td>x | y</td>",
    )


def test_setext_still_wins() raises:
    # A dash underline under text without pipes is a setext heading.
    assert_equal(
        render_heading_ids("abc\n---"),
        '<h2 id="abc">abc</h2>\n',
    )


def test_tasklist_unchecked() raises:
    assert_equal(
        render_gfm("- [ ] buy milk"),
        (
            '<ul>\n<li><input type="checkbox" disabled="" /> buy'
            " milk</li>\n</ul>\n"
        ),
    )


def test_tasklist_checked() raises:
    assert_contains(
        render_gfm("- [x] done"),
        '<input type="checkbox" checked="" disabled="" /> done',
    )


def test_tasklist_loose_list() raises:
    var html = render_gfm("- [ ] one\n\n- [ ] two\n")
    assert_contains(
        html, "<p>" + '<input type="checkbox" disabled="" /> one</p>'
    )
    assert_not_contains(html, 'disabled="" disabled')


def test_regular_list_untouched() raises:
    assert_equal(
        render_gfm("- plain item"), "<ul>\n<li>plain item</li>\n</ul>\n"
    )


def test_strikethrough() raises:
    assert_equal(render_gfm("~~gone~~"), "<p><del>gone</del></p>\n")


def test_strikethrough_with_emphasis() raises:
    assert_contains(render_gfm("~~*gone*~~"), "<del><em>gone</em></del>")


def test_single_tilde_strikethrough() raises:
    assert_equal(render_gfm("~soft~"), "<p><del>soft</del></p>\n")


def test_tilde_in_code_span() raises:
    assert_equal(render_gfm("`~~x~~`"), "<p><code>~~x~~</code></p>\n")


def test_footnote_basic() raises:
    var html = render_footnotes("Text[^1].\n\n[^1]: The note.")
    assert_contains(
        html,
        '<sup class="footnote-ref"><a href="#fn-1" id="fnref-1">[1]</a></sup>',
    )
    assert_contains(html, '<section class="footnotes" data-footnotes>')
    assert_contains(html, '<li id="fn-1">')
    assert_contains(
        html,
        (
            '<p>The note. <a href="#fnref-1" class="footnote-backref"'
            " data-footnote-backref>"
        ),
    )
    assert_not_contains(html, "[^1]")


def test_footnote_numbering_by_reference() raises:
    var html = render_footnotes(
        "B[^b] then A[^a].\n\n[^a]: alpha\n\n[^b]: beta"
    )
    assert_contains(html, 'href="#fn-1" id="fnref-1">[1]</a></sup> then')
    assert_contains(html, "<p>beta <a")
    assert_contains(html, '<li id="fn-2">')
    assert_contains(html, "<p>alpha <a")


def test_footnote_multiline_body() raises:
    var html = render_footnotes("T[^1].\n\n[^1]: first line\n    second line")
    assert_contains(html, "first line\nsecond line")


def test_footnote_undefined_ref_stays_literal() raises:
    assert_contains(render_footnotes("Text[^nope]."), "[^nope]")


def test_alert_basic() raises:
    var html = render_alerts("> [!NOTE]\n> Body text here.")
    assert_contains(html, '<div class="markdown-alert markdown-alert-note">')
    assert_contains(html, '<p class="markdown-alert-title">Note</p>')
    assert_contains(html, "<p>Body text here.</p>")
    assert_not_contains(html, "<blockquote>")


def test_alert_case_insensitive_and_inline_title() raises:
    var html = render_alerts("> [!WARNING] Be careful\n> more")
    assert_contains(html, "markdown-alert-warning")
    assert_contains(html, "<p>Be careful\nmore</p>")


def test_alert_unknown_type_is_quote() raises:
    var html = render_alerts("> [!custom]\n> body")
    assert_contains(html, "<blockquote>")
    assert_not_contains(html, "markdown-alert")


def test_alert_nested_content() raises:
    var html = render_alerts("> [!TIP]\n> - a\n> - b")
    assert_contains(html, "<ul>\n<li>a</li>\n<li>b</li>\n</ul>")


def test_heading_ids_dedupe() raises:
    var html = render_heading_ids("# Top\n\n## Top\n\n### Top")
    assert_contains(html, '<h1 id="top">')
    assert_contains(html, '<h2 id="top-1">')
    assert_contains(html, '<h3 id="top-2">')


def test_heading_id_punctuation_dropped() raises:
    assert_contains(
        render_heading_ids("## What's New? (2026)!"),
        '<h2 id="whats-new-2026">',
    )


def test_autolink_bare_https() raises:
    assert_equal(
        render_autolinks("From https://x.com/user/status/1/:"),
        (
            "<p>From <a"
            ' href="https://x.com/user/status/1/">https://x.com/user/status/1/</a>:</p>\n'
        ),
    )


def test_autolink_www() raises:
    assert_equal(
        render_autolinks("visit www.commonmark.org today"),
        (
            "<p>visit <a"
            ' href="http://www.commonmark.org">www.commonmark.org</a>'
            " today</p>\n"
        ),
    )


def test_autolink_trailing_punctuation() raises:
    assert_equal(
        render_autolinks("see https://example.com/a."),
        (
            "<p>see <a"
            ' href="https://example.com/a">https://example.com/a</a>.</p>\n'
        ),
    )


def test_autolink_balanced_parens() raises:
    assert_contains(
        render_autolinks("(visit https://example.com/q(a))"),
        '<a href="https://example.com/q(a)">https://example.com/q(a)</a>)',
    )


def test_autolink_unbalanced_paren_trimmed() raises:
    assert_contains(
        render_autolinks("(https://example.com/a)"),
        '(<a href="https://example.com/a">https://example.com/a</a>)',
    )


def test_autolink_lt_terminates() raises:
    assert_contains(
        render_autolinks("www.commonmark.org/he<lp"),
        (
            '<a href="http://www.commonmark.org/he">www.commonmark.org/he</a>&lt;lp'
        ),
    )


def test_autolink_after_letter_is_literal() raises:
    assert_equal(
        render_autolinks("xhttps://example.com"),
        "<p>xhttps://example.com</p>\n",
    )


def test_autolink_email() raises:
    assert_equal(
        render_autolinks("mail foo@bar.baz now"),
        '<p>mail <a href="mailto:foo@bar.baz">foo@bar.baz</a> now</p>\n',
    )


def test_autolink_invalid_email_literal() raises:
    assert_equal(
        render_autolinks("hello@mail+xyz.example"),
        "<p>hello@mail+xyz.example</p>\n",
    )


def test_heading_ids_default_off() raises:
    assert_equal(render_html("# Hello"), "<h1>Hello</h1>\n")


def test_heading_ids_opt_in() raises:
    assert_equal(
        render_heading_ids("## foo ##"),
        '<h2 id="foo">foo</h2>\n',
    )


def test_table_row_without_pipe_until_blank_line() raises:
    var html = render_gfm(
        "| a | b |\n| - | - |\n| 1 | 2 |\nNext row.\n\nParagraph."
    )
    assert_equal(
        html,
        (
            "<table>\n<thead>\n<tr>\n<th>a</th>\n<th>b</th>\n</tr>\n</thead>\n"
            "<tbody>\n<tr>\n<td>1</td>\n<td>2</td>\n</tr>\n"
            "<tr>\n<td>Next row.</td>\n<td></td>\n</tr>\n</tbody>\n</table>\n"
            "<p>Paragraph.</p>\n"
        ),
    )


def test_table_escaped_pipe_in_code_span() raises:
    var html = render_gfm("| `a\\|b` | c |\n| --- | --- |\n| `1\\|2` | 3 |")
    assert_contains(html, "<th><code>a|b</code></th>")
    assert_contains(html, "<td><code>1|2</code></td>")


def test_table_column_count_mismatch_normalized() raises:
    var html = render_gfm(
        "| a | b | c |\n| - | - | - |\n| 1 |\n| 1 | 2 | 3 | 4 |"
    )
    assert_contains(html, "<tr>\n<td>1</td>\n<td></td>\n<td></td>\n</tr>")
    assert_contains(html, "<tr>\n<td>1</td>\n<td>2</td>\n<td>3</td>\n</tr>")
    assert_not_contains(html, "<td>4</td>")


def test_table_header_mismatch_is_paragraph() raises:
    assert_equal(
        render_gfm("| abc | def |\n| --- |\n| bar |"),
        "<p>| abc | def |\n| --- |\n| bar |</p>\n",
    )


def test_table_without_body_omits_tbody() raises:
    var html = render_gfm("| abc | def |\n| --- | --- |")
    assert_contains(html, "</thead>\n</table>")
    assert_not_contains(html, "<tbody>")


def test_table_stops_at_block_construct() raises:
    var html = render_gfm(
        "| abc | def |\n| --- | --- |\n| bar | baz |\n> quote"
    )
    assert_contains(html, "</table>\n<blockquote>")


def test_tasklist_capital_x() raises:
    assert_contains(
        render_gfm("- [X] done"),
        '<input type="checkbox" checked="" disabled="" /> done',
    )


def test_tasklist_nested() raises:
    var html = render_gfm("- [x] foo\n  - [ ] bar\n  - [x] baz\n- [ ] bim")
    assert_contains(html, 'checked="" disabled="" /> foo\n<ul>')
    assert_contains(html, 'disabled="" /> bar')
    assert_contains(html, 'checked="" disabled="" /> baz')


def test_strikethrough_triple_tilde_is_literal() raises:
    assert_equal(render_gfm("a ~~~text~~~ b"), "<p>a ~~~text~~~ b</p>\n")


def test_footnote_inside_fenced_code_block() raises:
    var html = render_footnotes("```\n[^1]: not a footnote\n```")
    assert_contains(html, "[^1]: not a footnote")
    assert_not_contains(html, '<section class="footnotes"')


def test_heading_ids_collision_with_existing_suffix() raises:
    var html = render_heading_ids("# foo\n\n# foo-1\n\n# foo")
    assert_contains(html, '<h1 id="foo">foo</h1>')
    assert_contains(html, '<h1 id="foo-1">foo-1</h1>')
    assert_contains(html, '<h1 id="foo-2">foo</h1>')


def test_autolink_email_with_underscore() raises:
    var html = render_autolinks("mail first_last@example.com now")
    assert_equal(
        html,
        (
            "<p>mail <a"
            ' href="mailto:first_last@example.com">first_last@example.com</a>'
            " now</p>\n"
        ),
    )


def test_strikethrough_stops_at_paragraph() raises:
    assert_equal(
        render_gfm("This ~~has a\n\nnew paragraph~~."),
        "<p>This ~~has a</p>\n<p>new paragraph~~.</p>\n",
    )


def test_autolink_inside_markdown_link() raises:
    var html = render_autolinks("[visit https://example.com](http://other.com)")
    assert_equal(
        html,
        '<p><a href="http://other.com">visit https://example.com</a></p>\n',
    )


def test_extensions_default_off() raises:
    assert_equal(render_html("~~gone~~"), "<p>~~gone~~</p>\n")
    assert_equal(render_html("- [ ] task"), "<ul>\n<li>[ ] task</li>\n</ul>\n")
    assert_equal(render_html("| a |\n| - |"), "<p>| a |\n| - |</p>\n")


def test_autolink_rejects_split_domain() raises:
    assert_equal(
        render_autolinks("http://foo bar.com"),
        "<p>http://foo bar.com</p>\n",
    )


def test_inline_extensions_are_publicly_configurable() raises:
    assert_equal(
        render_inlines("~gone~", MarkdownOptions.gfm()),
        "<del>gone</del>",
    )


def test_block_extensions_are_publicly_configurable() raises:
    var tree = parse_blocks("| a |\n| - |", MarkdownOptions(tables=True))
    assert_equal(tree.nodes[tree.nodes[tree.root].children[0]].kind, B_TABLE)


def test_autolink_email_domain_may_end_in_digit() raises:
    assert_equal(
        render_autolinks("foo@bar.b1"),
        '<p><a href="mailto:foo@bar.b1">foo@bar.b1</a></p>\n',
    )


def test_autolink_email_inside_text_node() raises:
    assert_contains(
        render_autolinks("contact:foo@bar.baz"),
        'contact:<a href="mailto:foo@bar.baz">foo@bar.baz</a>',
    )


def test_autolink_protocols() raises:
    var html = render_autolinks("mailto:foo@bar.baz xmpp:foo@bar.baz/txt@bin")
    assert_contains(
        html,
        '<a href="mailto:foo@bar.baz">mailto:foo@bar.baz</a>',
    )
    assert_contains(
        html,
        '<a href="xmpp:foo@bar.baz/txt@bin">xmpp:foo@bar.baz/txt@bin</a>',
    )


def test_autolink_trims_entity_like_suffix() raises:
    assert_contains(
        render_autolinks("www.commonmark.org/search?q=x&hl;"),
        (
            '<a href="http://www.commonmark.org/search?q=x">'
            "www.commonmark.org/search?q=x</a>&amp;hl;"
        ),
    )


def test_footnote_repeated_references_have_unique_ids() raises:
    var html = render_footnotes("one[^a] two[^a]\n\n[^a]: note")
    assert_contains(html, 'id="fnref-1"')
    assert_contains(html, 'id="fnref-1-2"')
    assert_contains(html, 'href="#fnref-1-2" class="footnote-backref"')


def test_escaped_footnote_reference_does_not_emit_section() raises:
    var html = render_footnotes("\\[^a]\n\n[^a]: note")
    assert_equal(html, "<p>[^a]</p>\n")


def test_footnote_label_may_contain_colon() raises:
    var html = render_footnotes("x[^a:b]\n\n[^a:b]: note")
    assert_contains(html, "<p>note <a")
    assert_not_contains(html, "b]: note")


def test_footnote_syntax_inside_html_block_is_preserved() raises:
    var html = render_footnotes("<div>\n[^a]: literal\n</div>")
    assert_contains(html, "[^a]: literal")
    assert_not_contains(html, 'class="footnotes"')


def test_heading_id_uses_displayed_link_text() raises:
    assert_equal(
        render_heading_ids("# [Hello](https://example.com)"),
        '<h1 id="hello"><a href="https://example.com">Hello</a></h1>\n',
    )


def test_heading_id_uses_image_alt_and_ignores_entity_punctuation() raises:
    var html = render_heading_ids("# ![Rocket](r.png) A &amp; B")
    assert_contains(html, 'id="rocket-a--b"')


def test_alert_marker_requires_separator() raises:
    var html = render_alerts("> [!NOTE]not an alert")
    assert_contains(html, "<blockquote>")
    assert_not_contains(html, "markdown-alert")


def test_allow_raw_html_escapes_block_and_inline() raises:
    var opts = MarkdownOptions(allow_raw_html=False)
    var block_html = render_html("<div>hello</div>\n", opts)
    assert_not_contains(block_html, "<div>")
    assert_contains(block_html, "&lt;div&gt;hello&lt;/div&gt;")
    var inline_html = render_html("a <span>b</span> c", opts)
    assert_not_contains(inline_html, "<span>")
    assert_contains(inline_html, "&lt;span&gt;b&lt;/span&gt;")
    # Autolinks still render as anchors.
    var autolink = render_html("See <https://example.com>", opts)
    assert_contains(autolink, '<a href="https://example.com">')


def test_heading_slug_public_api() raises:
    assert_equal(heading_slug("Hello, World!"), "hello-world")
    assert_equal(heading_slug("What's New? (2026)!"), "whats-new-2026")
    assert_equal(heading_slug("!!!"), "section")
    assert_equal(heading_slug("A &amp; B"), "a--b")


def test_footnote_crlf_normalization() raises:
    var html = render_footnotes("Text[^1].\r\n\r\n[^1]: Note line 1\r\n    line 2\r\n")
    assert_contains(html, 'id="fn-1"')
    assert_contains(html, "Note line 1\nline 2")
    assert_not_contains(html, "\r")


def test_footnote_inside_indented_code_block() raises:
    var html_spaces = render_footnotes("Ref[^1].\n\n    [^1]: code not footnote\n")
    assert_contains(html_spaces, "<pre><code>[^1]: code not footnote\n</code></pre>")
    assert_not_contains(html_spaces, 'class="footnotes"')
    var html_tab = render_footnotes("Ref[^1].\n\n\t[^1]: tab code not footnote\n")
    assert_contains(html_tab, "[^1]: tab code not footnote")
    assert_not_contains(html_tab, 'class="footnotes"')


def main() raises:
    TestSuite.discover_tests[__functions_in_module()]().run()
