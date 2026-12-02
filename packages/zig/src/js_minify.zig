//! Conservative, ASI-safe JavaScript minifier for embedded bridge scripts.
//!
//! Strips line/block comments, indentation, blank lines, and redundant
//! horizontal whitespace while preserving strings, template literals, regex
//! literals, and newline statement boundaries needed by Automatic Semicolon
//! Insertion (ASI). Designed to run at build time in `build.zig` with zero
//! external dependencies.
const std = @import("std");

fn isIdentStart(c: u8) bool {
    return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or c == '_' or c == '$' or c >= 0x80;
}

fn isIdentPart(c: u8) bool {
    return isIdentStart(c) or (c >= '0' and c <= '9');
}

fn isRegexPrecedingKeyword(ident: []const u8) bool {
    const keywords = [_][]const u8{
        "return", "case",       "throw", "typeof", "void", "delete",
        "new",    "in",         "of",    "else",   "do",   "yield",
        "await",  "instanceof",
    };
    for (keywords) |kw| {
        if (std.mem.eql(u8, ident, kw)) return true;
    }
    return false;
}

fn canStartRegex(last_sig: u8, last_ident: []const u8) bool {
    if (last_sig == 0) return true;
    if (last_ident.len > 0) return isRegexPrecedingKeyword(last_ident);
    return switch (last_sig) {
        '(', '[', '{', ',', ';', ':', '=', '!', '?', '&', '|', '^', '~', '+', '-', '*', '%', '<', '>', '\n' => true,
        else => false,
    };
}

fn canDropNewline(last_sig: u8, next_char: u8) bool {
    if (last_sig == 0) return true;
    if (next_char == '}') return true;
    return switch (last_sig) {
        '{', ';', ',', '(', '[', ':', '?', '&', '|', '=', '<', '>' => true,
        else => false,
    };
}

fn needsSpaceBefore(last_sig: u8, next_char: u8, prev_had_space: bool) bool {
    if (!prev_had_space or last_sig == 0) return false;
    if (isIdentPart(last_sig) and isIdentPart(next_char)) return true;
    if (last_sig == '+' and next_char == '+') return true;
    if (last_sig == '-' and next_char == '-') return true;
    if (last_sig == '/' and (next_char == '/' or next_char == '*')) return true;
    if (isIdentPart(last_sig) and (next_char == '`' or next_char == '/')) return true;
    if (last_sig >= '0' and last_sig <= '9' and next_char == '.') return true;
    if (last_sig == '?' and next_char == '.') return true;
    if (last_sig == '<' and next_char == '!') return true;
    return false;
}

fn copyQuotedString(out: *std.ArrayListUnmanaged(u8), allocator: std.mem.Allocator, src: []const u8, start: usize) !usize {
    const quote = src[start];
    var i = start;
    try out.append(allocator, quote);
    i += 1;
    while (i < src.len) {
        const c = src[i];
        try out.append(allocator, c);
        i += 1;
        if (c == '\\' and i < src.len) {
            try out.append(allocator, src[i]);
            i += 1;
        } else if (c == quote) {
            break;
        }
    }
    return i;
}

fn copyTemplateLiteral(out: *std.ArrayListUnmanaged(u8), allocator: std.mem.Allocator, src: []const u8, start: usize) !usize {
    var i = start;
    try out.append(allocator, '`');
    i += 1;
    var expr_brace_depth: usize = 0;
    while (i < src.len) {
        const c = src[i];
        if (expr_brace_depth == 0) {
            try out.append(allocator, c);
            i += 1;
            if (c == '\\' and i < src.len) {
                try out.append(allocator, src[i]);
                i += 1;
            } else if (c == '$' and i < src.len and src[i] == '{') {
                try out.append(allocator, '{');
                i += 1;
                expr_brace_depth = 1;
            } else if (c == '`') {
                break;
            }
        } else {
            if (c == '\'' or c == '"') {
                i = try copyQuotedString(out, allocator, src, i);
            } else if (c == '`') {
                i = try copyTemplateLiteral(out, allocator, src, i);
            } else if (c == '{') {
                expr_brace_depth += 1;
                try out.append(allocator, c);
                i += 1;
            } else if (c == '}') {
                expr_brace_depth -= 1;
                try out.append(allocator, c);
                i += 1;
            } else {
                try out.append(allocator, c);
                i += 1;
            }
        }
    }
    return i;
}

fn copyRegexLiteral(out: *std.ArrayListUnmanaged(u8), allocator: std.mem.Allocator, src: []const u8, start: usize) !usize {
    var i = start;
    try out.append(allocator, '/');
    i += 1;
    var in_class = false;
    while (i < src.len) {
        const c = src[i];
        try out.append(allocator, c);
        i += 1;
        if (c == '\\' and i < src.len) {
            try out.append(allocator, src[i]);
            i += 1;
        } else if (c == '[') {
            in_class = true;
        } else if (c == ']') {
            in_class = false;
        } else if (c == '/' and !in_class) {
            break;
        } else if (c == '\n') {
            break;
        }
    }
    // Copy regex flags (g, i, m, s, u, y, d, v)
    while (i < src.len and isIdentStart(src[i])) {
        try out.append(allocator, src[i]);
        i += 1;
    }
    return i;
}

pub fn minify(allocator: std.mem.Allocator, raw_src: []const u8) ![]u8 {
    var src = raw_src;
    if (std.mem.startsWith(u8, src, "\xEF\xBB\xBF")) {
        src = src[3..];
    }

    var out: std.ArrayListUnmanaged(u8) = .empty;
    errdefer out.deinit(allocator);
    try out.ensureTotalCapacity(allocator, src.len);

    var i: usize = 0;
    var last_sig: u8 = 0;
    var last_ident: []const u8 = "";
    var pending_space = false;
    var pending_newline = false;

    while (i < src.len) {
        const c = src[i];

        // Horizontal whitespace
        if (c == ' ' or c == '\t' or c == '\r') {
            pending_space = true;
            i += 1;
            continue;
        }

        // Newline
        if (c == '\n') {
            pending_newline = true;
            i += 1;
            continue;
        }

        // Line comment
        if (c == '/' and i + 1 < src.len and src[i + 1] == '/') {
            i += 2;
            while (i < src.len and src[i] != '\n') : (i += 1) {}
            continue;
        }

        // Block comment
        if (c == '/' and i + 1 < src.len and src[i + 1] == '*') {
            i += 2;
            var saw_newline = false;
            while (i + 1 < src.len and !(src[i] == '*' and src[i + 1] == '/')) : (i += 1) {
                if (src[i] == '\n') saw_newline = true;
            }
            if (i + 1 < src.len) i += 2 else i = src.len;
            if (saw_newline) {
                pending_newline = true;
            } else {
                pending_space = true;
            }
            continue;
        }

        // Flush separator before next token
        if (pending_newline and !canDropNewline(last_sig, c)) {
            try out.append(allocator, '\n');
            last_sig = '\n';
            last_ident = "";
        } else if (needsSpaceBefore(last_sig, c, pending_space or pending_newline)) {
            try out.append(allocator, ' ');
        }
        pending_space = false;
        pending_newline = false;

        // Quoted string literal
        if (c == '\'' or c == '"') {
            i = try copyQuotedString(&out, allocator, src, i);
            last_sig = c;
            last_ident = "";
            continue;
        }

        // Template literal
        if (c == '`') {
            i = try copyTemplateLiteral(&out, allocator, src, i);
            last_sig = '`';
            last_ident = "";
            continue;
        }

        // Regex literal vs division
        if (c == '/' and canStartRegex(last_sig, last_ident)) {
            i = try copyRegexLiteral(&out, allocator, src, i);
            last_sig = ')';
            last_ident = "";
            continue;
        }

        // Identifier or numeric token
        if (isIdentPart(c)) {
            const tok_start = i;
            while (i < src.len and isIdentPart(src[i])) : (i += 1) {}
            const tok = src[tok_start..i];
            try out.appendSlice(allocator, tok);
            last_sig = tok[tok.len - 1];
            last_ident = if (isIdentStart(tok[0])) tok else "";
            continue;
        }

        // Punctuator
        try out.append(allocator, c);
        last_sig = c;
        last_ident = "";
        i += 1;
    }

    return out.toOwnedSlice(allocator);
}

test "minifier strips comments and redundant whitespace while preserving strings, regexes, templates, and ASI" {
    const allocator = std.testing.allocator;
    const sample =
        \\// leading comment
        \\/* block
        \\   comment */
        \\function demo(a, b) {
        \\  const s = "hello // not a comment /* nope */";
        \\  const t = `line 1
        \\  line 2 ${a + b}`;
        \\  const r = /foo\/[a/b]+/gi;
        \\  const d = a / b;
        \\  const sum = a + +b;
        \\  return r.test(s) ? t : d + sum
        \\}
    ;
    const min = try minify(allocator, sample);
    defer allocator.free(min);

    try std.testing.expect(std.mem.indexOf(u8, min, "leading comment") == null);
    try std.testing.expect(std.mem.indexOf(u8, min, "block") == null);
    try std.testing.expect(std.mem.indexOf(u8, min, "\"hello // not a comment /* nope */\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, min, "`line 1\n  line 2 ${a + b}`") != null);
    try std.testing.expect(std.mem.indexOf(u8, min, "/foo\\/[a/b]+/gi") != null);
    try std.testing.expect(std.mem.indexOf(u8, min, "a/b") != null);
    try std.testing.expect(std.mem.indexOf(u8, min, "a+ +b") != null);
    try std.testing.expect(min.len < sample.len);
}

test "minifier shrinks craft-bridge.js substantially without dropping key symbols" {
    const allocator = std.testing.allocator;
    const raw = @embedFile("js/craft-bridge.js");
    const min = try minify(allocator, raw);
    defer allocator.free(min);

    // 110 KB raw should compress well below 75 KB after stripping docs/comments/indentation.
    try std.testing.expect(min.len < 75 * 1024);
    try std.testing.expect(std.mem.indexOf(u8, min, "__craftBridgeResult") != null);
    try std.testing.expect(std.mem.indexOf(u8, min, "webkit.messageHandlers.craft") != null);
}
