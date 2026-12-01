import Foundation
import UIKit
import TelegramCore

final class FcodegramGiftsGlassHeader: UIView, UITextFieldDelegate {
    struct FilterState {
        var query: String = ""
        var sort: FcodegramGiftSortMode = .dateDesc
        var filter: FcodegramGiftTypeFilter = .all
    }

    var onChange: ((FilterState) -> Void)?
    private(set) var state = FilterState()

    private let blurView: UIVisualEffectView
    private let searchField: UITextField
    private let sortButton: UIButton
    private let segmentControl: UISegmentedControl

    override init(frame: CGRect) {
        self.blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        self.searchField = UITextField()
        self.sortButton = UIButton(type: .system)
        self.segmentControl = UISegmentedControl(items: ["Все", "NFT", "Обычные"])
        super.init(frame: frame)

        self.backgroundColor = .clear
        self.clipsToBounds = false

        self.blurView.layer.cornerRadius = 16.0
        self.blurView.layer.masksToBounds = true
        self.blurView.layer.borderWidth = 0.5
        self.blurView.layer.borderColor = UIColor.white.withAlphaComponent(0.22).cgColor
        self.addSubview(self.blurView)

        self.searchField.placeholder = "Поиск (#номер, модель, фон...)"
        self.searchField.font = .systemFont(ofSize: 14.0)
        self.searchField.clearButtonMode = .whileEditing
        self.searchField.returnKeyType = .search
        self.searchField.autocorrectionType = .no
        self.searchField.backgroundColor = UIColor.label.withAlphaComponent(0.06)
        self.searchField.layer.cornerRadius = 10.0
        self.searchField.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        self.searchField.leftViewMode = .always
        self.searchField.delegate = self
        self.searchField.addTarget(self, action: #selector(searchChanged), for: .editingChanged)
        self.blurView.contentView.addSubview(self.searchField)

        self.sortButton.titleLabel?.font = .systemFont(ofSize: 13.0, weight: .semibold)
        self.sortButton.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.16)
        self.sortButton.setTitleColor(.systemBlue, for: .normal)
        self.sortButton.layer.cornerRadius = 10.0
        self.sortButton.showsMenuAsPrimaryAction = true
        self.blurView.contentView.addSubview(self.sortButton)

        self.segmentControl.selectedSegmentIndex = 0
        self.segmentControl.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        self.blurView.contentView.addSubview(self.segmentControl)

        self.rebuildSortMenu()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateCounts(total: Int, nftCount: Int) {
        let regularCount = max(0, total - nftCount)
        self.segmentControl.setTitle("Все (\(total))", forSegmentAt: 0)
        self.segmentControl.setTitle("NFT (\(nftCount))", forSegmentAt: 1)
        self.segmentControl.setTitle("Обычные (\(regularCount))", forSegmentAt: 2)
    }

    private func rebuildSortMenu() {
        self.sortButton.setTitle("⇅ \(self.state.sort.shortTitle)", for: .normal)
        let actions = FcodegramGiftSortMode.allCases.map { mode in
            UIAction(
                title: mode.title,
                state: mode == self.state.sort ? .on : .off,
                handler: { [weak self] _ in
                    guard let self else { return }
                    self.state.sort = mode
                    self.rebuildSortMenu()
                    self.onChange?(self.state)
                }
            )
        }
        self.sortButton.menu = UIMenu(title: "Сортировка подарков", children: actions)
    }

    @objc private func searchChanged() {
        self.state.query = self.searchField.text ?? ""
        self.onChange?(self.state)
    }

    @objc private func segmentChanged() {
        self.state.filter = FcodegramGiftTypeFilter(rawValue: self.segmentControl.selectedSegmentIndex) ?? .all
        self.onChange?(self.state)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    static let preferredHeight: CGFloat = 94.0

    override func layoutSubviews() {
        super.layoutSubviews()
        let side: CGFloat = 12.0
        let container = CGRect(x: side, y: 0.0, width: max(120.0, self.bounds.width - side * 2.0), height: self.bounds.height)
        self.blurView.frame = container

        let pad: CGFloat = 10.0
        let gap: CGFloat = 8.0
        let sortW: CGFloat = 86.0
        let row1H: CGFloat = 34.0
        let innerW = max(80.0, container.width - pad * 2.0)

        self.searchField.frame = CGRect(x: pad, y: pad, width: max(60.0, innerW - sortW - gap), height: row1H)
        self.sortButton.frame = CGRect(x: self.searchField.frame.maxX + gap, y: pad, width: sortW, height: row1H)
        self.segmentControl.frame = CGRect(x: pad, y: pad + row1H + gap, width: innerW, height: 30.0)
    }
}
