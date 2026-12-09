/// Moving the cursor inside the command being typed at a shell prompt, by clicking or with ↑ and ↓.
///
/// A shell only moves its cursor one character at a time with ← and →. The terminal knows where each character of the
/// command is on screen, so it can turn a click or a move to another row into that many arrow presses. This works the
/// same in zsh, bash, and other line editors, including bash, where ↑ would otherwise show the previous command.
extension TerminalScreen {
    /// The rows that hold the command being typed, on screen.
    public struct CommandInput: Equatable, Sendable {
        /// The first row of the command, and the column where typing starts on it, after the prompt.
        public var firstRow: Int
        public var firstColumn: Int
        public var lastRow: Int
        /// Whether shell integration reported where the prompt ends. Without it the rows are an estimate.
        public var marked: Bool
    }

    /// The command at the prompt, while the shell is waiting for one: from shell integration when it reports the prompt,
    /// or else the rows joined to the cursor's row by wrapping or by a line that ends in `\`, after a prompt that ends in
    /// `$ `, `# `, `% `, `> `, or `❯ `. Nil on the alternate screen, while a program reads the mouse, and at other input
    /// such as a password prompt, so a click never types arrow keys into it.
    public var commandInput: CommandInput? {
        guard !usingAlternate, mouseTracking == .off, cursorVisible else { return nil }
        let cursor = cursorRow
        // While a command runs, such as ssh, the prompt on screen is not the one shell integration marked.
        if
            let mark = commandMarks.last, mark.outputLine == nil, let inputLine = mark.inputLine,
            let inputColumn = mark.inputColumn
        {
            let top = absoluteLine(ofRow: 0)
            let first = inputLine - top
            guard first <= cursor else { return nil }
            let last = lastCommandRow(from: cursor)
            return first < 0
                ? CommandInput(firstRow: 0, firstColumn: 0, lastRow: last, marked: true)
                : CommandInput(firstRow: first, firstColumn: min(inputColumn, cols), lastRow: last, marked: true)
        }
        var first = cursor
        while first > 0, continues(first - 1), !startsContinuationPrompt(first) { first -= 1 }
        let start = promptEnd(inRow: first)
        guard start > 0, first < cursor || start <= cursorCol || cursorAtRowEnd else { return nil }
        return CommandInput(firstRow: first, firstColumn: start, lastRow: lastCommandRow(from: cursor), marked: false)
    }

    /// How many characters the cursor has to move to reach `row` and `column`, inside `input`: negative to the left. A
    /// position before the command starts is its first character, and one after the end of a line is that line's end.
    /// `origin` is where the cursor is, when it differs from `cursorRow` and `cursorCol`, such as after moves that were
    /// sent but not drawn yet.
    public func commandMove(
        to row: Int,
        column: Int,
        in input: CommandInput,
        from origin: (row: Int, column: Int)? = nil
    ) -> Int {
        let start = origin ?? (cursorRow, cursorAtRowEnd ? cols : cursorCol)
        return characterIndex(row: row, column: column, in: input) - characterIndex(
            row: start.row,
            column: start.column,
            in: input
        )
    }

    /// The characters before `row` and `column`, counted from the start of the command. A wide character is one
    /// character in two cells; a line that wrapped joins the next without a character, and a line break is one.
    public func characterIndex(row: Int, column: Int, in input: CommandInput) -> Int {
        let row = min(max(row, input.firstRow), input.lastRow)
        var index = 0
        for line in input.firstRow..<row {
            let span = editableSpan(of: line, in: input)
            index += characters(inRow: line, from: span.start, to: span.end) + (softWrapped(line) ? 0 : 1)
        }
        let span = editableSpan(of: row, in: input)
        var target = min(max(column, span.start), span.end)
        if target < cols, target > span.start, cell(row: row, col: target).width == 0 {
            target -= 1
        }
        return index + characters(inRow: row, from: span.start, to: target)
    }

    /// Where the command's characters are in a row: after the prompt on the first row, and up to the last character,
    /// or the cursor when it is after trailing spaces.
    private func editableSpan(of row: Int, in input: CommandInput) -> (start: Int, end: Int) {
        let start = row == input.firstRow ? input.firstColumn : 0
        var end: Int
        if softWrapped(row) {
            end = cols
        } else {
            end = 0
            for column in stride(from: cols - 1, through: 0, by: -1) where cell(row: row, col: column).character != " " {
                end = column + 1
                break
            }
            if row == cursorRow {
                end = max(end, cursorAtRowEnd ? cols : cursorCol)
            }
        }
        return (start, max(start, end))
    }

    private func characters(inRow row: Int, from start: Int, to end: Int) -> Int {
        guard start < end else { return 0 }
        var count = 0
        for column in start..<min(end, cols) where cell(row: row, col: column).width != 0 { count += 1 }
        return count
    }

    /// Whether the row's text runs on to the next row without a line break: filled to the last column, as the terminal
    /// wraps a long command and line editors redraw it. A row that ends in blanks ends in a line break, even when the
    /// terminal wrapped it: readline (bash) draws a line break in the command by filling the rest of the row with spaces.
    private func softWrapped(_ row: Int) -> Bool {
        let last = cell(row: row, col: cols - 1)
        return last.character != " " || last.width == 0
    }

    /// Whether the command goes on from `row` to the next row.
    private func continues(_ row: Int) -> Bool {
        guard row + 1 < rows else { return false }
        return cell(row: row, col: cols - 1).wraps || softWrapped(row) || lineText(row).hasSuffix("\\")
    }

    /// A `> ` at the start of a row after a line ending in `\` is the shell's continuation prompt: the lines above were
    /// already sent and can no longer be edited.
    private func startsContinuationPrompt(_ row: Int) -> Bool {
        !softWrapped(row - 1) && lineText(row).hasPrefix("> ")
    }

    private func lastCommandRow(from row: Int) -> Int {
        var last = row
        while continues(last), !lineText(last + 1).isEmpty, !startsContinuationPrompt(last + 1) { last += 1 }
        return last
    }

    /// Where typing starts on a prompt row without shell integration: after the first `$ `, `# `, `% `, `> `, or
    /// `❯ `, or at the start of the row.
    private func promptEnd(inRow row: Int) -> Int {
        var column = 0
        var previous: Character?
        while column < cols {
            let character = cell(row: row, col: column).character
            if character == " ", let previous, "$#%>❯".contains(previous) {
                return column + 1
            }
            if cell(row: row, col: column).width != 0 {
                previous = character
            }
            column += 1
        }
        return 0
    }
}
