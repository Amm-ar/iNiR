.pragma library

// Reads the choices out of a USSD menu: "1. Balance" on lines of their own, or "Select 1 for balance, 2 for data" in one.
// Returns { intro, options: [{ key, label }] }; what is not clearly a choice stays in the intro.

const KEY = "(\\d{1,2}|[*#])"

function _plain(text) { // Arabic and Persian digits count like any other
    return text.replace(/[٠-٩]/g, d => d.charCodeAt(0) - 0x660).replace(/[۰-۹]/g, d => d.charCodeAt(0) - 0x6f0)
}
function _distinct(options) { return new Set(options.map(o => o.key)).size === options.length }
function _tidy(label) { return label.replace(/^[\s.,:;،؛–-]+|[\s,;،؛]+$/g, "") }

function parse(text) {
    const whole = String(text ?? "").replace(/\r\n?/g, "\n").trim()
    const lines = whole.split("\n").map(line => line.trim())

    // A line each. A mark after the number makes it a choice; with only a space ("1 Balance", "5 GB left") two must agree.
    const marked = new RegExp("^[\\[(]?" + KEY + "\\s*(?:[.):\\]=>]|-+|–)+\\s*(?=\\D)(.+)$")
    const spaced = new RegExp("^" + KEY + "\\s+(?=\\D)(.+)$")
    for (const [shape, least] of [[marked, 1], [spaced, 2]]) {
        const options = [], intro = []
        for (const line of lines) {
            const found = shape.exec(_plain(line))
            if (found && !_inline(line)) options.push({ key: found[1], label: _tidy(found[2]).replace(/^(for|to)\s+/i, "") })
            else intro.push(line)
        }
        if (options.length >= least && _distinct(options)) return { intro: intro.join("\n").trim(), options: options }
    }
    return _inline(whole) ?? { intro: whole, options: [] }
}

// Several in one line: "1.Balance 2.Data 0.Exit", "Press 1 for balance, 2 for data", "اضغط 1 للرصيد 2 للباقات".
function _inline(text) {
    const at = new RegExp("(^|[\\s,;،؛(])(?:(?:or|and|press|select|dial|enter|اضغط|أو|او|و)\\s+)*" + KEY
        + "(?:\\s*(?:[.):=>]|-+|–)+\\s*(?=[^\\d\\s])|\\s+(?:for|to)\\s+|\\s+(?=ل))", "gi")
    const plain = _plain(text), found = []
    for (let m; (m = at.exec(plain)) !== null;) found.push({ key: m[2], from: m.index, to: at.lastIndex })
    if (found.length < 2) return null
    const options = found.map((f, i) => ({ key: f.key, label: _tidy(plain.slice(f.to, found[i + 1]?.from ?? plain.length)) }))
    if (!_distinct(options) || options.some(o => o.label.length === 0)) return null
    return { intro: _tidy(text.slice(0, found[0].from)), options: options }
}
