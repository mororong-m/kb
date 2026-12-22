import UIKit

// MARK: - 자판 설정 (여기 글자만 바꾸면 배열이 바뀜)

enum Layout {
    static let symbolRow1 = ["(", ")", "#", "@", "x", "*", "_", "-", "^", ">", "<"]
    static let symbolRow2 = ["\"", "'", ",", "=", "+", ":", ";", "?", "!", "\\", "/"]
    static let numberRow = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]

    static let koreanRows = ["ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ", "ㅁㄴㅇㄹㅎㅗㅓㅏㅣ", "ㅋㅌㅊㅍㅠㅜㅡ"]
    static let englishRows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]

    static let koreanShift: [Character: Character] = [
        "ㅂ": "ㅃ", "ㅈ": "ㅉ", "ㄷ": "ㄸ", "ㄱ": "ㄲ", "ㅅ": "ㅆ",
        "ㅐ": "ㅒ", "ㅔ": "ㅖ",
    ]

    // fn 판 (\u{FE0E}는 이모지 말고 글자 모양으로 나오게 하는 표시)
    static let fnRow1 = ["♥\u{FE0E}", "{", "}", "[", "]", "✔\u{FE0E}", "←", "→", "↑", "↓", "※", "~"]
    static let fnRow2 = ["■", "☑\u{FE0E}", "□", "✦", "★", "♪", "÷", "●", "◆", "√", "≠", "%"]
    static let fnRow3 = ["·", "ㅇㅁㅇ/", "ㄴㅂㄴ", "ㄴㅁㄴ", "^ㅁ^", "ㅇㅂㅇ/", "ㅇㅅㅇ;;"]
}

// MARK: - 색

enum Palette {
    static let background = UIColor.black
    static let key = UIColor(white: 0.07, alpha: 1)
    static let special = UIColor(white: 0.12, alpha: 1)
    static let pressed = UIColor(white: 0.25, alpha: 1)
    static let text = UIColor(white: 0.6, alpha: 1)
    static let faint = UIColor(white: 0.3, alpha: 1)
    static let activeText = UIColor.white
}

// MARK: - 키 버튼

enum KeyAction {
    case text(String)
    case letter(Character)
    case shift, backspace, space, enter, lang, period
    case cursorLeft, cursorRight, fn
}

final class KeyButton: UIButton {
    var action: KeyAction = .text("")
    var isSpecial = false { didSet { updateColor() } }
    var isOn = false { didSet { updateColor() } }

    override var isHighlighted: Bool { didSet { updateColor() } }

    func updateColor() {
        if isHighlighted || isOn {
            backgroundColor = Palette.pressed
        } else {
            backgroundColor = isSpecial ? Palette.special : Palette.key
        }
    }
}

// MARK: - 터치 영역
// 키 사이 틈을 눌러도 가장 가까운 키가 눌리게 한다 (죽은 자리 없애기)

final class TouchArea: UIView {
    var slop: CGFloat = 6

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        if hit is KeyButton { return hit }
        guard self.point(inside: point, with: event) else { return hit }

        var best: KeyButton?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for key in allKeys(in: self) where isShown(key) {
            let frame = key.convert(key.bounds, to: self)
            guard frame.insetBy(dx: -slop, dy: -slop).contains(point) else { continue }
            let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
            let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
            let distance = hypot(dx, dy)
            if distance < bestDistance {
                bestDistance = distance
                best = key
            }
        }
        return best ?? hit
    }

    private func allKeys(in view: UIView) -> [KeyButton] {
        var result: [KeyButton] = []
        for sub in view.subviews {
            if let key = sub as? KeyButton {
                result.append(key)
            } else {
                result += allKeys(in: sub)
            }
        }
        return result
    }

    private func isShown(_ key: UIView) -> Bool {
        var v: UIView? = key
        while let current = v, current !== self {
            if current.isHidden || current.alpha < 0.01 { return false }
            v = current.superview
        }
        return true
    }
}

// MARK: - 키보드

final class KeyboardViewController: UIInputViewController {
    private let composer = HangulComposer()
    private var isKorean = true
    private var isShifted = false
    private var isFnOn = false

    private var letterButtons: [[KeyButton]] = []
    private var shiftButton: KeyButton!
    private var langButton: KeyButton!
    private var fnButton: KeyButton!
    private var lettersArea: UIStackView!
    private var fnArea: UIStackView!

    private var repeatTimer: Timer?
    // 꾹 누르기: 0.45초 뒤부터 연타. 연타 간격은 예전 지우기(0.08초)보다 80% 빠르게
    private let repeatDelay: TimeInterval = 0.45
    private let repeatInterval: TimeInterval = 0.08 / 1.8

    private let symbolHeight: CGFloat = 29
    private let rowHeight: CGFloat = 33
    private let gap: CGFloat = 4

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.background
        inputView?.backgroundColor = Palette.background

        let touchArea = TouchArea()
        touchArea.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(touchArea)

        let root = UIStackView()
        root.axis = .vertical
        root.spacing = gap
        root.translatesAutoresizingMaskIntoConstraints = false
        touchArea.addSubview(root)

        NSLayoutConstraint.activate([
            touchArea.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            touchArea.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            touchArea.topAnchor.constraint(equalTo: view.topAnchor),
            touchArea.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            root.leadingAnchor.constraint(equalTo: touchArea.leadingAnchor, constant: 3),
            root.trailingAnchor.constraint(equalTo: touchArea.trailingAnchor, constant: -3),
            root.topAnchor.constraint(equalTo: touchArea.topAnchor, constant: 4),
            root.bottomAnchor.constraint(equalTo: touchArea.bottomAnchor, constant: -3),
        ])
        let total = symbolHeight * 2 + rowHeight * 5 + gap * 6 + 8
        let height = view.heightAnchor.constraint(equalToConstant: total)
        height.priority = UILayoutPriority(999)
        height.isActive = true

        root.addArrangedSubview(simpleRow(Layout.symbolRow1, height: symbolHeight, fontSize: 14))
        root.addArrangedSubview(simpleRow(Layout.symbolRow2, height: symbolHeight, fontSize: 14))
        root.addArrangedSubview(simpleRow(Layout.numberRow, height: rowHeight, fontSize: 17))

        // 글자 판
        let row1 = (0..<10).map { _ in makeTypingKey(.letter("a")) }
        let row2 = (0..<9).map { _ in makeTypingKey(.letter("a")) }
        let row3 = (0..<7).map { _ in makeTypingKey(.letter("a")) }
        shiftButton = makeKey(.shift, title: "⇧", special: true)
        let backspace = makeBackspace()

        lettersArea = UIStackView(arrangedSubviews: [
            equalRow(row1, height: rowHeight, widthRatio: 1.0),
            equalRow(row2, height: rowHeight, widthRatio: 0.9),
            thirdRow(shift: shiftButton, letters: row3, backspace: backspace),
        ])
        lettersArea.axis = .vertical
        lettersArea.spacing = gap
        letterButtons = [row1, row2, row3]

        // fn 판 (글자 판 자리에 대신 뜸)
        let fn1 = Layout.fnRow1.map { makeTypingKey(.text($0), title: $0, fontSize: 15) }
        let fn2 = Layout.fnRow2.map { makeTypingKey(.text($0), title: $0, fontSize: 15) }
        let fn3 = Layout.fnRow3.map { makeTypingKey(.text($0), title: $0, fontSize: 12) }
        let fnBackspace = makeBackspace()
        let fn3Row = UIStackView(arrangedSubviews: fn3 + [fnBackspace])
        fn3Row.axis = .horizontal
        fn3Row.spacing = 5
        fn3Row.distribution = .fill
        for b in fn3.dropFirst() { b.widthAnchor.constraint(equalTo: fn3[0].widthAnchor, multiplier: 1.6).isActive = true }
        fnBackspace.widthAnchor.constraint(equalTo: fn3[0].widthAnchor, multiplier: 1.6).isActive = true
        fn3Row.heightAnchor.constraint(equalToConstant: rowHeight).isActive = true

        fnArea = UIStackView(arrangedSubviews: [
            equalRow(fn1, height: rowHeight, widthRatio: 1.0),
            equalRow(fn2, height: rowHeight, widthRatio: 1.0),
            fn3Row,
        ])
        fnArea.axis = .vertical
        fnArea.spacing = gap
        fnArea.isHidden = true

        root.addArrangedSubview(lettersArea)
        root.addArrangedSubview(fnArea)

        // 맨 아랫줄
        // 커서 이동: 글자는 간신히 보이게 작고 흐리게
        let left = makeRepeatKey(.cursorLeft, title: "◀", fontSize: 9)
        let right = makeRepeatKey(.cursorRight, title: "▶", fontSize: 9)
        left.setTitleColor(Palette.faint, for: .normal)
        right.setTitleColor(Palette.faint, for: .normal)
        fnButton = makeKey(.fn, title: "fn", special: true, fontSize: 15)
        langButton = makeKey(.lang, title: "한", special: true, fontSize: 14)
        let space = makeKey(.space, title: "space", fontSize: 14)
        let period = makeKey(.period, title: ".")
        let enter = makeKey(.enter, title: "↵", special: true)
        root.addArrangedSubview(bottomRow([left, right, fnButton, langButton, space, period, enter]))

        refreshLetters()
    }

    // MARK: 줄 만들기

    private func makeKey(_ action: KeyAction, title: String = "", special: Bool = false, fontSize: CGFloat = 18) -> KeyButton {
        let b = KeyButton(type: .custom)
        b.action = action
        b.setTitle(title, for: .normal)
        b.setTitleColor(Palette.text, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: fontSize, weight: .light)
        b.titleLabel?.adjustsFontSizeToFitWidth = true
        b.titleLabel?.minimumScaleFactor = 0.6
        b.layer.cornerRadius = 6
        b.isSpecial = special
        // 손을 뗄 때가 아니라 닿는 순간 입력 (빨리 칠 때 씹히지 않게)
        b.addTarget(self, action: #selector(keyTapped(_:)), for: .touchDown)
        return b
    }

    private func makeBackspace() -> KeyButton {
        return makeRepeatKey(.backspace, title: "⌫", fontSize: 18)
    }

    /// 누르면 한 번, 꾹 누르면 계속 (지우기, 커서 이동)
    private func makeRepeatKey(_ action: KeyAction, title: String, fontSize: CGFloat) -> KeyButton {
        let b = makeKey(action, title: title, special: true, fontSize: fontSize)
        makeRepeating(b)
        return b
    }

    /// 글자·숫자·특수문자 키: 누르면 한 번, 꾹 누르면 연타
    private func makeTypingKey(_ action: KeyAction, title: String = "", fontSize: CGFloat = 18) -> KeyButton {
        let b = makeKey(action, title: title, fontSize: fontSize)
        makeRepeating(b)
        return b
    }

    private func makeRepeating(_ b: KeyButton) {
        b.removeTarget(self, action: #selector(keyTapped(_:)), for: .touchDown)
        b.addTarget(self, action: #selector(repeatDown(_:)), for: .touchDown)
        b.addTarget(self, action: #selector(repeatUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
    }

    private func simpleRow(_ keys: [String], height: CGFloat, fontSize: CGFloat) -> UIView {
        let buttons = keys.map { key -> KeyButton in
            // 붙임표는 너무 짧아 안 보여서 화면에만 길게 그린다 (입력은 그대로 -)
            let b = makeTypingKey(.text(key), title: key == "-" ? "\u{2013}" : key, fontSize: fontSize)
            if key == "-" || key == "_" {
                b.titleLabel?.font = .systemFont(ofSize: fontSize, weight: .semibold)
            }
            return b
        }
        return equalRow(buttons, height: height, widthRatio: 1.0)
    }

    private func equalRow(_ buttons: [KeyButton], height: CGFloat, widthRatio: CGFloat) -> UIView {
        let container = UIView()
        let stack = UIStackView(arrangedSubviews: buttons)
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            stack.widthAnchor.constraint(equalTo: container.widthAnchor, multiplier: widthRatio),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            container.heightAnchor.constraint(equalToConstant: height),
        ])
        return container
    }

    private func thirdRow(shift: KeyButton, letters: [KeyButton], backspace: KeyButton) -> UIView {
        let stack = UIStackView(arrangedSubviews: [shift] + letters + [backspace])
        stack.axis = .horizontal
        stack.spacing = 5
        stack.distribution = .fill
        for b in letters.dropFirst() {
            b.widthAnchor.constraint(equalTo: letters[0].widthAnchor).isActive = true
        }
        shift.widthAnchor.constraint(equalTo: letters[0].widthAnchor, multiplier: 1.4).isActive = true
        backspace.widthAnchor.constraint(equalTo: letters[0].widthAnchor, multiplier: 1.4).isActive = true
        stack.heightAnchor.constraint(equalToConstant: rowHeight).isActive = true
        return stack
    }

    private func bottomRow(_ buttons: [KeyButton]) -> UIView {
        let stack = UIStackView(arrangedSubviews: buttons)
        stack.axis = .horizontal
        stack.spacing = 5
        stack.distribution = .fill
        // ◀, ▶, fn, 한, space(나머지), ., ↵
        let ratios: [CGFloat] = [0.095, 0.095, 0.09, 0.09, 0, 0.09, 0.14]
        for (b, r) in zip(buttons, ratios) where r > 0 {
            let w = b.widthAnchor.constraint(equalTo: stack.widthAnchor, multiplier: r)
            w.priority = UILayoutPriority(999)
            w.isActive = true
        }
        stack.heightAnchor.constraint(equalToConstant: rowHeight).isActive = true
        return stack
    }

    // MARK: 한글/영문, Shift, fn 반영

    private func refreshLetters() {
        let rows = isKorean ? Layout.koreanRows : Layout.englishRows
        for (rowIndex, row) in rows.enumerated() {
            for (i, ch) in row.enumerated() {
                let button = letterButtons[rowIndex][i]
                button.action = .letter(ch)
                var shown = ch
                if isShifted {
                    shown = isKorean ? (Layout.koreanShift[ch] ?? ch) : Character(ch.uppercased())
                }
                button.setTitle(String(shown), for: .normal)
            }
        }
        shiftButton.setTitle(isShifted ? "⬆︎" : "⇧", for: .normal)
        shiftButton.isOn = isShifted
        langButton.setTitle(isKorean ? "한" : "A", for: .normal)
        fnButton.isOn = isFnOn
        lettersArea.isHidden = isFnOn
        fnArea.isHidden = !isFnOn
    }

    // MARK: 입력

    private func apply(_ edit: HangulComposer.Edit) {
        for _ in 0..<edit.deleteCount { textDocumentProxy.deleteBackward() }
        if !edit.insert.isEmpty { textDocumentProxy.insertText(edit.insert) }
    }

    private func insertPlain(_ text: String) {
        composer.reset()
        textDocumentProxy.insertText(text)
    }

    /// 입력창이 바깥에서 바뀌었으면 (카톡 전송으로 비워짐, 커서 이동 등) 조합을 버린다.
    /// 커서 바로 앞이 지금 조합 중인 글자가 아니면 이어서 조합하지 않는다.
    private func syncComposer() {
        guard composer.isComposing else { return }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        if !before.hasSuffix(composer.composing) {
            composer.reset()
        }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        syncComposer()
    }

    @objc private func keyTapped(_ sender: KeyButton) {
        switch sender.action {
        case .letter(let ch):
            if isKorean {
                let typed = isShifted ? (Layout.koreanShift[ch] ?? ch) : ch
                syncComposer()
                apply(composer.input(typed))
            } else {
                insertPlain(isShifted ? ch.uppercased() : String(ch))
            }
            if isShifted { isShifted = false; refreshLetters() }
        case .text(let s):
            insertPlain(s)
        case .space:
            insertPlain(" ")
        case .period:
            insertPlain(".")
        case .enter:
            insertPlain("\n")
        case .shift:
            isShifted.toggle()
            refreshLetters()
        case .lang:
            composer.reset()
            isKorean.toggle()
            isShifted = false
            isFnOn = false
            refreshLetters()
        case .fn:
            composer.reset()
            isFnOn.toggle()
            refreshLetters()
        case .backspace, .cursorLeft, .cursorRight:
            break
        }
    }

    // MARK: 지우기·커서 — 누르면 한 번, 꾹 누르면 계속

    @objc private func repeatDown(_ sender: KeyButton) {
        repeatTimer?.invalidate()
        repeatTimer = nil

        // 첫 번째는 평소처럼, 연타부터는 step으로
        let step: () -> Void
        switch sender.action {
        case .letter(let ch):
            let typed: String
            if isKorean {
                typed = String(isShifted ? (Layout.koreanShift[ch] ?? ch) : ch)
            } else {
                typed = isShifted ? ch.uppercased() : String(ch)
            }
            keyTapped(sender)
            // 연타는 조합을 끊고 낱자로 넣는다 (받침에 붙거나 겹자음이 되지 않게)
            step = { [weak self] in self?.insertPlain(typed) }
        case .text(let s):
            insertPlain(s)
            step = { [weak self] in self?.insertPlain(s) }
        case .backspace:
            deleteOnce()
            step = { [weak self] in self?.deleteOnce() }
        case .cursorLeft:
            moveCursor(-1)
            step = { [weak self] in self?.moveCursor(-1) }
        case .cursorRight:
            moveCursor(1)
            step = { [weak self] in self?.moveCursor(1) }
        default:
            keyTapped(sender)
            return
        }

        repeatTimer = Timer.scheduledTimer(withTimeInterval: repeatDelay, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.repeatTimer = Timer.scheduledTimer(withTimeInterval: self.repeatInterval, repeats: true) { _ in
                step()
            }
        }
    }

    private func moveCursor(_ offset: Int) {
        composer.reset()
        textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
    }

    @objc private func repeatUp() {
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    private func deleteOnce() {
        syncComposer()
        if let edit = composer.backspace() {
            apply(edit)
        } else {
            textDocumentProxy.deleteBackward()
        }
    }
}
