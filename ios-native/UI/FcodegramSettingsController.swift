import Foundation
import UIKit
import AsyncDisplayKit
import Display
import AccountContext
import TelegramCore
import TelegramPresentationData

public final class FcodegramSettingsViewController: ViewController {
    private let context: AccountContext
    private let tableController: FcodegramSettingsTableController

    public init(context: AccountContext) {
        self.context = context
        self.tableController = FcodegramSettingsTableController(context: context)
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: presentationData))
        self.title = "Fcodegram"
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public func loadDisplayNode() {
        self.displayNode = ASDisplayNode()
        self.displayNodeDidLoad()
    }

    override public func displayNodeDidLoad() {
        super.displayNodeDidLoad()
        self.addChild(self.tableController)
        self.displayNode.view.addSubview(self.tableController.view)
        self.tableController.didMove(toParent: self)
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let topInset = self.navigationLayout(layout: layout).navigationFrame.maxY
        self.tableController.view.frame = CGRect(
            x: 0.0,
            y: topInset,
            width: layout.size.width,
            height: max(0.0, layout.size.height - topInset)
        )
    }
}

private final class FcodegramSettingsTableController: UITableViewController {
    private let context: AccountContext

    private enum Section: Int, CaseIterable {
        case antiDelete = 0
        case shadowBan = 1
        case ghostMode = 2
        case cleanupAndQoL = 3

        var title: String {
            switch self {
            case .antiDelete: return "Anti-Delete и История (ЛС)"
            case .shadowBan: return "Shadow Ban"
            case .ghostMode: return "Ghost Mode (Режим призрака)"
            case .cleanupAndQoL: return "Чистка и удобства"
            }
        }
    }

    init(context: AccountContext) {
        self.context = context
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.tableView.register(UITableViewCell.self, forCellReuseIdentifier: "fc_cell")
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStateChanged),
            name: FcodegramStore.stateDidChangeNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleStateChanged() {
        self.tableView.reloadData()
    }

    override func numberOfSections(in tableView: UITableView) -> Int {
        return Section.allCases.count
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return Section(rawValue: section)?.title
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section) {
        case .antiDelete: return 7
        case .shadowBan: return 1
        case .ghostMode: return 4
        case .cleanupAndQoL: return 6
        case .none: return 0
        }
    }

    private func makeSwitch(isOn: Bool, tag: Int) -> UISwitch {
        let sw = UISwitch()
        sw.isOn = isOn
        sw.tag = tag
        sw.addTarget(self, action: #selector(switchChanged(_:)), for: .valueChanged)
        return sw
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
        let store = FcodegramStore.shared
        cell.selectionStyle = .none

        switch Section(rawValue: indexPath.section) {
        case .antiDelete:
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "Anti-Delete (ЛС — все удалённые)"
                cell.accessoryView = makeSwitch(isOn: store.antiDeleteEnabled, tag: 100)
            case 1:
                cell.textLabel?.text = "Окно в группах (мин)"
                cell.detailTextLabel?.text = store.antiDeleteGroupWindowMinutes == 0 ? "Все" : "\(store.antiDeleteGroupWindowMinutes) мин"
                cell.accessoryType = .disclosureIndicator
                cell.selectionStyle = .default
            case 2:
                cell.textLabel?.text = "Сохранять удалённые в каналах"
                cell.accessoryView = makeSwitch(isOn: store.antiDeleteChannels, tag: 102)
            case 3:
                cell.textLabel?.text = "Сохранять исчезающие фото/видео"
                cell.accessoryView = makeSwitch(isOn: store.saveExpiringMedia, tag: 103)
            case 4:
                cell.textLabel?.text = "Блокировать уведомление о скриншоте"
                cell.accessoryView = makeSwitch(isOn: store.blockScreenshotNotification, tag: 104)
            case 5:
                cell.textLabel?.text = "Последние изменения (ЛС)"
                cell.detailTextLabel?.text = "\(store.recentDmEdits().count)"
                cell.accessoryType = .disclosureIndicator
                cell.selectionStyle = .default
            default:
                cell.textLabel?.text = "Очистить все сохранённые удалённые"
                cell.textLabel?.textColor = .systemRed
                cell.detailTextLabel?.text = "\(store.deletedMessagesCount())"
                cell.selectionStyle = .default
            }
        case .shadowBan:
            cell.textLabel?.text = "Список Shadow Ban"
            cell.detailTextLabel?.text = "\(store.shadowBannedEntries().count)"
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
        case .ghostMode:
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "Не отправлять «прочитано»"
                cell.accessoryView = makeSwitch(isOn: store.ghostHideRead, tag: 200)
            case 1:
                cell.textLabel?.text = "Не отправлять «печатает...»"
                cell.accessoryView = makeSwitch(isOn: store.ghostHideTyping, tag: 201)
            case 2:
                cell.textLabel?.text = "Скрыть статус «в сети»"
                cell.accessoryView = makeSwitch(isOn: store.ghostHideOnline, tag: 202)
            default:
                cell.textLabel?.text = "Скрытый просмотр сторис"
                cell.accessoryView = makeSwitch(isOn: store.ghostHideStoriesRead, tag: 203)
            }
        case .cleanupAndQoL:
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "Скрыть рекламу в каналах"
                cell.accessoryView = makeSwitch(isOn: store.hideSponsored, tag: 300)
            case 1:
                cell.textLabel?.text = "Скрыть «Подарите Premium»"
                cell.accessoryView = makeSwitch(isOn: store.hideGiftPremium, tag: 301)
            case 2:
                cell.textLabel?.text = "Сохранять из чатов с запретом (noforwards)"
                cell.accessoryView = makeSwitch(isOn: store.bypassNoForwards, tag: 302)
            case 3:
                cell.textLabel?.text = "Отключить свайп на след. канал"
                cell.accessoryView = makeSwitch(isOn: store.disableNextChannelSwipe, tag: 303)
            case 4:
                cell.textLabel?.text = "Время с секундами (ЧЧ:ММ:СС)"
                cell.accessoryView = makeSwitch(isOn: store.showSecondsInTimestamp, tag: 304)
            default:
                cell.textLabel?.text = "ID / DC / дата рег. в профиле"
                cell.accessoryView = makeSwitch(isOn: store.showPeerIdAndRegDate, tag: 305)
            }
        case .none:
            break
        }
        return cell
    }

    @objc private func switchChanged(_ sender: UISwitch) {
        let store = FcodegramStore.shared
        switch sender.tag {
        case 100: store.antiDeleteEnabled = sender.isOn
        case 102: store.antiDeleteChannels = sender.isOn
        case 103: store.saveExpiringMedia = sender.isOn
        case 104: store.blockScreenshotNotification = sender.isOn
        case 200: store.ghostHideRead = sender.isOn
        case 201: store.ghostHideTyping = sender.isOn
        case 202: store.ghostHideOnline = sender.isOn
        case 203: store.ghostHideStoriesRead = sender.isOn
        case 300: store.hideSponsored = sender.isOn
        case 301: store.hideGiftPremium = sender.isOn
        case 302: store.bypassNoForwards = sender.isOn
        case 303: store.disableNextChannelSwipe = sender.isOn
        case 304: store.showSecondsInTimestamp = sender.isOn
        case 305: store.showPeerIdAndRegDate = sender.isOn
        default: break
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch Section(rawValue: indexPath.section) {
        case .antiDelete:
            if indexPath.row == 1 {
                let alert = UIAlertController(title: "Окно Anti-Delete в группах", message: "Сколько минут сохранять удалённые сообщения в группах", preferredStyle: .actionSheet)
                for mins in [1, 3, 5, 10, 30, 0] {
                    let label = mins == 0 ? "Без ограничения (все)" : "\(mins) мин"
                    alert.addAction(UIAlertAction(title: label, style: .default, handler: { _ in
                        FcodegramStore.shared.antiDeleteGroupWindowMinutes = mins
                        tableView.reloadData()
                    }))
                }
                alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
                self.present(alert, animated: true)
            } else if indexPath.row == 5 {
                let vc = FcodegramDmEditsViewController()
                let nav = UINavigationController(rootViewController: vc)
                self.present(nav, animated: true)
            } else if indexPath.row == 6 {
                let alert = UIAlertController(title: "Очистить удалённые?", message: "Все локально сохранённые метки удалённых сообщений будут сброшены.", preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "Очистить", style: .destructive, handler: { _ in
                    let _ = FcodegramStore.shared.clearAllDeletedMessages()
                    tableView.reloadData()
                }))
                alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
                self.present(alert, animated: true)
            }
        case .shadowBan:
            let vc = FcodegramShadowBanViewController()
            let nav = UINavigationController(rootViewController: vc)
            self.present(nav, animated: true)
        default:
            break
        }
    }
}

private final class FcodegramShadowBanViewController: UITableViewController, UISearchResultsUpdating {
    private var allEntries: [FcodegramShadowBanEntry] = []
    private var filteredEntries: [FcodegramShadowBanEntry] = []
    private let searchController = UISearchController(searchResultsController: nil)

    init() {
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Shadow Ban"
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(closeTapped))
        self.searchController.obscuresBackgroundDuringPresentation = false
        self.searchController.searchResultsUpdater = self
        self.searchController.searchBar.placeholder = "Поиск по имени, @нику или ID"
        self.navigationItem.searchController = self.searchController
        self.reloadEntries()
    }

    @objc private func closeTapped() {
        self.dismiss(animated: true)
    }

    private func reloadEntries() {
        self.allEntries = FcodegramStore.shared.shadowBannedEntries()
        self.applyFilter()
    }

    private func applyFilter() {
        let q = (self.searchController.searchBar.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            self.filteredEntries = self.allEntries
        } else {
            self.filteredEntries = self.allEntries.filter { entry in
                entry.displayName.lowercased().contains(q)
                    || (entry.username?.lowercased().contains(q) ?? false)
                    || "\(entry.peerId)".contains(q)
            }
        }
        self.tableView.reloadData()
    }

    func updateSearchResults(for searchController: UISearchController) {
        self.applyFilter()
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return max(1, self.filteredEntries.count)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        if self.filteredEntries.isEmpty {
            cell.textLabel?.text = "Список пуст"
            cell.textLabel?.textColor = .secondaryLabel
            cell.selectionStyle = .none
            return cell
        }
        let entry = self.filteredEntries[indexPath.row]
        cell.textLabel?.text = entry.displayName
        if let uname = entry.username, !uname.isEmpty {
            cell.detailTextLabel?.text = "@\(uname) · ID \(entry.peerId)"
        } else {
            cell.detailTextLabel?.text = "ID \(entry.peerId)"
        }
        cell.imageView?.image = Self.makeAvatarBadge(name: entry.displayName, peerId: entry.peerId)
        return cell
    }

    override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        return !self.filteredEntries.isEmpty
    }

    override func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt indexPath: IndexPath) {
        if editingStyle == .delete, indexPath.row < self.filteredEntries.count {
            let entry = self.filteredEntries[indexPath.row]
            FcodegramStore.shared.removeShadowBan(entry.peerId)
            self.reloadEntries()
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.row < self.filteredEntries.count else { return }
        let entry = self.filteredEntries[indexPath.row]
        let alert = UIAlertController(title: entry.displayName, message: "Убрать пользователя из Shadow Ban?", preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Убрать из Shadow Ban", style: .destructive, handler: { _ in
            FcodegramStore.shared.removeShadowBan(entry.peerId)
            self.reloadEntries()
        }))
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        self.present(alert, animated: true)
    }

    private static func makeAvatarBadge(name: String, peerId: Int64) -> UIImage {
        let size = CGSize(width: 36, height: 36)
        let colors: [UIColor] = [.systemBlue, .systemIndigo, .systemTeal, .systemPurple, .systemOrange, .systemPink, .systemGreen]
        let color = colors[Int(abs(peerId)) % colors.count]
        let initial = String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            let rect = CGRect(origin: .zero, size: size)
            color.setFill()
            UIBezierPath(ovalIn: rect).fill()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 16, weight: .semibold),
                .foregroundColor: UIColor.white,
            ]
            let text = (initial.isEmpty ? "?" : initial) as NSString
            let textSize = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: (size.width - textSize.width) / 2.0, y: (size.height - textSize.height) / 2.0), withAttributes: attrs)
        }
    }
}

private final class FcodegramDmEditsViewController: UITableViewController {
    private var records: [FcodegramDmEditRecord] = []

    init() {
        super.init(style: .insetGrouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        self.title = "Изменения (ЛС)"
        self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: "Очистить", style: .plain, target: self, action: #selector(clearTapped))
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(closeTapped))
        self.records = FcodegramStore.shared.recentDmEdits()
    }

    @objc private func clearTapped() {
        FcodegramStore.shared.clearDmEdits()
        self.records = []
        self.tableView.reloadData()
    }

    @objc private func closeTapped() {
        self.dismiss(animated: true)
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return max(1, self.records.count)
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.selectionStyle = .none
        if self.records.isEmpty {
            cell.textLabel?.text = "Пока нет зафиксированных правок в ЛС"
            cell.textLabel?.textColor = .secondaryLabel
            return cell
        }
        let rec = self.records[indexPath.row]
        let fmt = DateFormatter()
        fmt.dateFormat = "dd.MM HH:mm:ss"
        let dt = fmt.string(from: Date(timeIntervalSince1970: TimeInterval(rec.editedAt)))
        cell.textLabel?.text = "\(rec.peerName) · \(dt)"
        cell.textLabel?.font = .systemFont(ofSize: 13, weight: .semibold)
        cell.detailTextLabel?.numberOfLines = 0
        cell.detailTextLabel?.text = "Было: \(rec.oldText)\nСтало: \(rec.newText)"
        return cell
    }
}
