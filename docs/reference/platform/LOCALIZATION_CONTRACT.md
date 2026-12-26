# Localization Contract

## Source Policy

- Source language is Polish (`pl`) in every string catalog under `macUSB/Resources/`.
- New localized UI copy must be authored in Polish first; DEBUG-only text follows the separate runtime contract below.

## Runtime Policy

- All user-facing UI text available outside DEBUG originates from localization catalog keys rather than prelocalized literal strings.
- DEBUG-only UI text is displayed as untranslated English literals from code and has no localization keys or catalog entries. This exception includes controls, statuses, summary values, and alert messages; these literals are excluded from automatic string extraction.
- Semantic localization identifiers follow `area.feature.element`, with additional segments where needed. Polish source text and translations are catalog values; code references the same key in its owning table.
- Localized UI state, workflow payloads, and helper transport must carry localization keys for as long as possible.
- APIs that accept localization keys should receive keys directly.
- Resolve a key with `String(localized:)` only at the presentation boundary when an API requires a `String`.
- Helper localization keys and app-side rendering keys must stay synchronized.
- In helper workflow transport/rendering, `titleKey` and `statusKey` fields must always carry localization catalog keys, never prelocalized literal text.

## Language Set Consistency

Supported language handling must remain coherent between runtime behavior and localization catalog.

`LanguageManager` resolves the effective language from the saved selection or system-language detection in automatic mode. Its `locale` and `layoutDirection` describe that same language; layout direction follows Foundation's character direction for the locale's language, including right-to-left Persian (`fa`).

`Options → Language` is a single picker bound to the saved selection, so only the chosen item is checked: `Automatic` or one language. The detected language is not marked separately. The relaunch prompt appears only when the effective language after the change differs from the language the current process runs in, so switching between `Automatic` and the same language chosen manually needs no relaunch.

The main SwiftUI flow explicitly injects both values into its root environment and refreshes them when the selected language changes. The downloader coordinator injects both values into its separate `NSHostingController` root when the window opens; language changes are locked while that window is open. SwiftUI sheets and child views inherit the values from their owning root. Native menus and AppKit alerts continue to use the existing `AppleLanguages` and language-change restart flow.

## Catalog and Table Map

Each `.xcstrings` file represents a separate localization table in the app bundle. The table name is the filename without its extension; a key prefix does not choose a table.

The table map covers localized text; DEBUG-only English literals are outside catalog ownership.

| Catalog | Table | Scope |
| --- | --- | --- |
| `macUSB/Resources/App.xcstrings` | `App` | Welcome screen, system menu bar and its actions, update checks, language/restart UI, permission and notification prompts, diagnostic-log export, helper status/repair/readiness/trust UI, startup toasts, and the Tools-menu raw-image warning and picker. |
| `macUSB/Resources/Analysis.xcstrings` | `Analysis` | Source and USB selection, requirements, analysis progress/results, recognition and compatibility messages, capacity alerts, transitions, and the manual SHA-256 action, sheet, and errors across all supported workflows. |
| `macUSB/Resources/Summary.xcstrings` | `Summary` | Complete pre-start summary: selected source/target, process and duration cards, permissions, Linux/raw-image guidance, Windows boot-mode/automatic configuration, Rosetta status/license UI, start/back actions, destructive confirmation, and Windows helper-capability preflight errors. |
| `macUSB/Resources/Downloader.xcstrings` | `Downloader` | Downloader discovery, selection, download, verification, installer assembly, disk-image output, IPSW files, cleanup, summary, alerts, and completion notifications. Shared labels used by downloader have downloader-owned copies; its system-menu entry belongs to `App`. |
| `macUSB/Resources/Creator.xcstrings` | `Creator` | USB execution, cancellation, unmount recovery, progress, and helper workflow titles/statuses for macOS, Windows, Linux, and manual raw images. Shared execution labels have creator-owned copies. Summary copies of labels also used during execution stay in `Summary`. |
| `macUSB/Resources/FinishUSB.xcstrings` | `FinishUSB` | Finish result, Linux/raw-image final error cards, cleanup, duration, next-step guidance, safe/forced ejection, and USB completion notifications. Shared finish labels have finish-owned copies. |
| `macUSB/Resources/Localizable.xcstrings` | `Localizable` (default) | Residual shared and legacy entries for areas without a dedicated catalog. Active app/menu/helper UI, analysis, and pre-start summary text use their named tables. |

Named-table lookups use `String(localized: ..., table: "App")`, `Text(..., tableName: "Analysis")`, or a `LocalizedStringResource` that carries the owning table. Summary, Creator, Downloader, and FinishUSB use the same APIs with their respective table names. Dynamic-key rendering and extraction anchors use the same owning table; intentionally indirect keys are manually managed. Resource-valued divider titles, macOS architecture messages, and Windows BIOS/UEFI card titles/descriptions carry their table through intermediate APIs so Xcode does not extract them into `Localizable`.

## Workflow and Shared Key Names

Keys specific to a workflow must contain its name. Follow the established Creator/Finish naming scheme: the stage or area comes first, followed by `macos`, `windows`, `linux`, or `raw_image`, then the feature and element. More precise macOS families such as `ppc`, `catalina`, `sierra`, `mavericks`, or `tiger` can follow `macos`.

Examples:

- `app.macos.tiger.override.message`
- `analysis.macos.architecture.intel_incompatible.title`
- `analysis.windows.server.unsupported_edition.description`
- `analysis.linux.unknown.display_name`
- `summary.windows.autounattend.card.title`
- `summary.macos.ppc.process.restore`
- `summary.raw_image.unreadable.description`
- `creator.windows.workflow.prepare_target.status`

Text common to several workflows uses universal stage/element keys, such as `analysis.action.proceed`, `analysis.usb.requirements.capacity`, `summary.action.start`, `summary.process.unmount`, or `creator.workflow.cleanup_temp.status`. Do not assign a shared stage label to a single workflow merely because it first appeared there. Existing Windows finish guidance retains its established `finish.nextsteps.windows.pc.*` identifiers.

The identifier prefix and table ownership are separate: every consumer must select the table explicitly, including dynamic lookup and extraction sites.

Helper workflow localization constants are shared between app and daemon and now emit `creator.*` identifiers. The IPC schema, workflow kinds, and technical stage identifiers remain unchanged. App-side decoding maps earlier `helper.workflow.*` title/status identifiers through `HelperWorkflowLocalizationKeys.catalogKey(for:)`, including individual macUSBoot phase statuses, before rendering them from `Creator`.

Removing an entry from `Localizable` is safe only after its remaining consumers have been checked; copied shared entries stay available to their original consumers. Migrated Polish source-text keys retain their exact effective Polish value explicitly under `pl` in the destination catalog. The App, Analysis, Summary, Creator, and FinishUSB migrations retained existing wording in all supported languages and mark intentionally indirect entries as manually managed. App, Analysis, and Summary contain explicit Polish values even where the previous source-text identifier supplied the Polish fallback. The slogan under the app name on Welcome is localized as `app.welcome.hero.slogan` in `App` and is shared with the Touch Bar; its line break is part of the value. The app name, detected product names, filenames, architecture labels, BIOS/UEFI abbreviations, and command examples remain existing verbatim data; no new translations are authored for them.

## Copy Style Contract

All localized UI text follows the Apple Human Interface Guidelines for [Writing](https://developer.apple.com/design/human-interface-guidelines/writing), [Alerts](https://developer.apple.com/design/human-interface-guidelines/alerts), [Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons), and [Menus](https://developer.apple.com/design/human-interface-guidelines/menus). Wording, terminology, and grammar in each language match the way macOS itself is localized in that language. When the HIG and a language's macOS localization differ in a language-specific detail, the macOS localization wins for that language.

### Voice and perspective

- Copy is concise, calm, specific, and neutral. Put the most important information first and remove words that do not add meaning.
- Describe states and results neutrally. When an action is needed, say directly what to do, starting with the action: "Nie można wysunąć nośnika. Zamknij aplikacje, które z niego korzystają, i spróbuj ponownie."
- Address the user directly when it helps, in direct questions, instructions, and hints such as "Możesz teraz odłączyć nośnik USB." Use the form of address listed for each language below and never mix forms within a language.
- Never use "we" or a plural first person for the app ("Zalecamy…", "We recommend…"). Use possessive pronouns only when they are needed for meaning.
- Use the first person singular only where macOS uses it in that language: in Polish progress statuses of an ongoing operation ("Kopiuję pliki instalatora…"), and in a user's own declaration ("Akceptuję" / "Agree"). Do not add personal pronouns or possessives to these statuses.
- Do not blame the user. Avoid interjections, exclamation marks, all-caps text, and courtesy padding such as "proszę" or "please". Keep the courtesy forms that are standard in a language's macOS localization, such as Japanese `〜してください` or Simplified Chinese `请`.
- Keep technical jargon, internal identifiers, and component names such as XPC, Mach service, `unregister`, or uid in diagnostic details. Main user-facing copy describes the problem and the next step.
- Describe data precisely. Distinguish a physical disk, a volume, and a disk image. Name the real target and scope of destructive operations, and never promise a result that has not been confirmed.
- Present a calculated estimate, such as remaining time, as an approximation. Use the wording of each language's macOS localization of `About %@ remaining` (Foundation duration formatting, as shown by Finder): Polish „Pozostało około 5 minut”, English "About 5 minutes remaining". Until the estimate is available, show the macOS status for estimating it (Polish „Szacuję pozostały czas…”, English "Estimating time remaining…"). Keep the macOS frame of the phrase, but inflect the number and unit correctly in each language, for example the Polish genitive after „około” („około 1 minuty”, „około 22 minut”).

### Text types

| Text type | Required form | Polish | English |
|---|---|---|---|
| Window, screen, or section title | Short name of the content or task | Wybór nośnika USB | USB Drive Selection |
| Field label | Name of the expected value | Nazwa wyświetlana | Display Name |
| Stage name | Noun phrase naming the stage | Weryfikacja zapisu | Verifying the Write |
| Progress of an ongoing operation | Language-specific macOS progress form, ending with an ellipsis | Kopiuję pliki instalatora… | Copying installer files… |
| State or waiting | Concise current state | Oczekiwanie na nośnik USB | Waiting for a USB Drive |
| Successful result | Neutral confirmation of the result | Nośnik jest gotowy do użycia | The drive is ready to use |
| Interruption | Actual result, distinguishing its cause | Przerwano tworzenie nośnika | Media creation was stopped |
| Error title | Specific problem without blame | Nie można wysunąć nośnika | The drive can’t be ejected |
| Cause | Short declarative sentence when the cause is known | Inna aplikacja używa tego nośnika. | Another app is using this drive. |
| Remedy | Direct instruction starting with the action | Zakończ tę aplikację i spróbuj ponownie. | Quit the app and try again. |
| Hint or next step | Natural direct address when it helps | Możesz teraz odłączyć nośnik USB. | You can now disconnect the USB drive. |
| Consequence warning | Unambiguous effect and scope | Wszystkie dane na nośniku „%@” zostaną wymazane. | All data on “%@” will be erased. |
| Confirmation question | Direct question about one decision | Wymazać „%@”? | Erase “%@”? |
| Action button | One or two words describing the result | Wymaż | Erase |
| Cancel button | The macOS system title | Anuluj | Cancel |
| Menu command | Action name; ellipsis when more input follows | Eksportuj logi diagnostyczne… | Export Diagnostic Logs… |
| Setting or toggle | What the option does when on | Automatycznie pomijaj ekran powitalny | Skip Welcome Screen Automatically |
| Notification | Self-contained event with a short result | Instalator jest gotowy | Installer Ready |
| User declaration | First person when it is the user's real statement | Akceptuję | Agree |

### Alerts and buttons

- Every alert title clearly and specifically describes the situation. Never use a generic title such as "Błąd", "Error", "Sukces!", or "UWAGA!".
- Informative text is added only when it adds value. It uses complete sentences and does not explain the buttons. When a control must be named, use "wybierz" / "choose" and the control's exact title.
- Button titles are verbs or verb phrases that describe the result. Never use "Tak"/"Nie" or "Yes"/"No". Use "OK" only to acknowledge a purely informational alert.
- A button that cancels the alert's action always uses the macOS Cancel title of the language ("Anuluj", "Cancel"). It is never the default button.
- A destructive confirmation names the operation on its action button and pairs it with Cancel. When the destructive action was not deliberately chosen, the button uses the destructive style. Data-erasing confirmations have no default button, so Return cannot confirm them accidentally.

### Punctuation and typography

- Titles of windows, sections, cards, banners, and alerts, as well as buttons, labels, menu items, and stage names, have no terminal period. A title that asks a question keeps its question mark. Write alert and banner titles as short headings and put additional sentences in the message.
- Descriptions, messages, causes, remedies, and hints are complete sentences that end according to the language's rules, including Japanese `。`, Simplified Chinese `。`, and Persian sentence punctuation.
- Use the ellipsis character `…` (U+2026), never three periods. Use it for ongoing progress and for commands, menu items, and placeholders that require further input. German follows macOS in putting a space before an ellipsis that follows a word (`Exportieren …`, `Dateien werden geladen …`).
- Use typographic apostrophes (`’`, or `ʼ` where macOS uses it, as in Ukrainian) and each language's macOS quotation marks: Polish `„…”`, German `„…“`, French `« … »` with non-breaking spaces, Russian and Ukrainian `«…»`, Persian `«…»`, Dutch `'…'`, and `“…”` in English, Spanish, Italian, Portuguese (Brazil), Turkish, Vietnamese, Japanese, and Simplified Chinese. Dutch follows macOS in using the straight apostrophe for both quotation marks and apostrophes (`programma's`).
- Quote names of user items substituted at run time, such as files, folders, volumes, and disks. Fixed names of tools and files, such as `createinstallmedia` and `InstallESD.dmg`, are quoted only in German.
- Quotation marks around names of interface elements follow each language's macOS localization:
  - Polish, English, Spanish, French, Italian, Dutch, Portuguese (Brazil), Turkish, and Vietnamese never quote names of controls, menus, commands, settings, apps, or standard folders.
  - German, Russian, Ukrainian, Persian, and Japanese quote a name that is cited rather than used as part of the sentence: the title of a button the user is told to click or choose, the name of a standard folder such as the Applications folder, and the name of a settings section referred to as that section. Russian and Ukrainian also quote such a section name in a button title, where it stays in the nominative (`Открыть «Полный доступ к диску»`). System Settings, apps, menu and settings path elements, and a permission that is turned on or missing are not quoted.
  - Simplified Chinese quotes every interface name cited in running text: places such as “系统设置”, settings and permissions the user turns on or opens, buttons, menus and commands, each path element, apps such as “终端” and “聚焦”, and standard folders. A name is not quoted in a button or menu item that opens it, or where it only describes what macUSB has, lacks, or requires.
- Keep diacritics, case, numeral agreement, and writing direction. Do not transfer English capitalization to other languages.
- English uses title-style capitalization for buttons, menu titles, menu items, window and section titles, stage names, field labels, badges, and alert or banner titles that are sentence fragments. English uses sentence-style capitalization for alert or banner titles that are complete sentences, messages, descriptions, statuses, list items, checkbox and toggle descriptions, placeholders, and help tags. Brazilian Portuguese and Turkish follow their macOS localization: title-style capitalization for buttons, menu titles, menu items, window and section titles, stage names, field labels, badges, and names of settings and permissions, and sentence-style capitalization for messages, descriptions, statuses, and other running text. Other languages use their own sentence-style rules.
- Texts of the same type shown together, such as neighboring field labels, summary rows, or statuses in one card, use the same capitalization pattern of their language. When an existing text breaks its language's rule, correct it instead of copying its pattern.
- Uppercase text appears only in design-defined badges.
- Format specifiers keep their type and meaning. Use positional specifiers (`%1$@`) whenever a language reorders them. Check every text after substitution of long drive names, paths, and version names.
- In Persian, wrap every substituted value (`%@`, `%1$@`, `%d`) in First Strong Isolate (U+2068) and Pop Directional Isolate (U+2069), so left-to-right names, paths, versions, and numbers keep their order inside right-to-left text.
- Numbers in UI text use Latin digits (0–9) in every language, including Persian, so they match sizes, speeds, versions, and other values shown next to them. When a number is formatted with a locale, for example to select plural forms, use that language's locale with the `@numbers=latn` keyword.
- Sizes, decimal numbers, and durations in UI text are formatted only through `LocalizedValueFormatter`. Decimal separators follow the region selected in System Settings, as the HIG requires, and byte units follow the app language (`18,41 GB`, French `18,41 Go`). A size always has a space before its unit, and its unit is part of the formatted value, never of the surrounding catalog text. Values that change live keep a fixed number of fraction digits.
- Durations use the abbreviated macOS style of the app language, including hours: Polish „7 min i 42 sek.”, English "7 min, 42 sec". Catalog texts insert the whole formatted duration through `%@`.
- Partial and total sizes use the macOS wording of `%@ of %@` in each language: Polish „3,7 GB z 12,4 GB”, English "3.7 GB of 12.4 GB". Persian has no macOS localization and uses `از`.
- Diagnostic logs do not use this formatting.

### Forms of address

| Language | Form | Example of direct address in macOS |
|---|---|---|
| Polish (`pl`) | 2nd person singular | Czy na pewno chcesz…? / Możesz… |
| English (`en`) | you | Are you sure you want to…? |
| German (`de`) | du | Möchtest du…? |
| Spanish (`es`) | tú | ¿Seguro que quieres…? |
| French (`fr`) | vous | Voulez-vous vraiment…? |
| Italian (`it`) | tu | Vuoi…? |
| Dutch (`nl`) | je | Weet je zeker dat je…? |
| Portuguese, Brazil (`pt-BR`) | você, with 3rd person verbs | Tem certeza de que deseja…? |
| Russian (`ru`) | вы | Вы действительно хотите…? |
| Ukrainian (`uk`) | ви | Ви дійсно хочете…? |
| Turkish (`tr`) | siz, with plural forms | …istediğinizden emin misiniz? |
| Vietnamese (`vi`) | bạn | Bạn có chắc chắn muốn…? |
| Japanese (`ja`) | Polite form without a pronoun | …してもよろしいですか？ |
| Simplified Chinese (`zh-Hans`) | 你, or no pronoun | 确定要…吗？ |
| Persian (`fa`) | شما, with plural verbs | آیا مطمئن هستید…؟ |

### Progress statuses

Each language uses its own macOS pattern for ongoing progress. Polish uses the first person singular present tense ("Pobieram pliki…", "Obliczam sumę SHA-256…"). English uses the gerund ("Downloading files…"). German, French, Russian, and Ukrainian use the noun or verb form that their macOS localization uses for the same operation ("Dateien werden geladen …" or "Laden …", "Téléchargement des fichiers…", "Загрузка файлов…"). Stage names in stage lists remain noun phrases in every language.

## Terminology and macOS References

User-facing terms follow the macOS localization of each language. Persian has no macOS localization: it uses consistent standard Persian computing terms with the same meaning.

### System names and places

The current macOS release localizations are the reference. When a supported macOS release names a setting differently, describe the setting by its current name.

| Language | System Settings | Privacy & Security | Full Disk Access | Login Items & Extensions | App Background Activity | Applications folder | Disk Utility |
|---|---|---|---|---|---|---|---|
| `pl` | Ustawienia systemowe | Prywatność i ochrona | Pełny dostęp do dysku | Rzeczy i rozszerzenia otwierane podczas logowania | Aktywność aplikacji w tle | Aplikacje | Narzędzie dyskowe |
| `en` | System Settings | Privacy & Security | Full Disk Access | Login Items & Extensions | App Background Activity | Applications | Disk Utility |
| `de` | Systemeinstellungen | Datenschutz & Sicherheit | Festplattenvollzugriff | Anmeldeobjekte & Erweiterungen | App-Hintergrundaktivitäten | Programme | Festplattendienstprogramm |
| `es` | Ajustes del Sistema | Privacidad y seguridad | Acceso total al disco | Ítems de inicio y extensiones | Actividad en segundo plano de las apps | Aplicaciones | Utilidad de Discos |
| `fr` | Réglages Système | Confidentialité et sécurité | Accès complet au disque | Ouverture et extensions | Activité des apps en arrière-plan | Applications | Utilitaire de disque |
| `it` | Impostazioni di Sistema | Privacy e sicurezza | Accesso completo al disco | Elementi login ed estensioni | Attività app in background | Applicazioni | Utility Disco |
| `ja` | システム設定 | プライバシーとセキュリティ | フルディスクアクセス | ログイン項目と機能拡張 | アプリのバックグラウンドでのアクティビティ | アプリケーション | ディスクユーティリティ |
| `nl` | Systeeminstellingen | Privacy en beveiliging | Volledige schijftoegang | Inlogonderdelen en extensies | App-activiteit op achtergrond | Apps | Schijfhulpprogramma |
| `pt-BR` | Ajustes do Sistema | Privacidade e Segurança | Acesso Total ao Disco | Itens de Início de Sessão e Extensões | Atividade de apps em segundo plano | Aplicativos | Utilitário de Disco |
| `ru` | Системные настройки | Конфиденциальность и безопасность | Полный доступ к диску | Объекты входа и расширения | Фоновая активность приложений | Программы | Дисковая утилита |
| `tr` | Sistem Ayarları | Gizlilik ve Güvenlik | Tam Disk Erişimi | Oturum Açma Öğeleri ve Genişletmeler | Uygulamanın Arka Plan Aktivitesi | Uygulamalar | Disk İzlencesi |
| `uk` | Системні параметри | Приватність і безпека | Повний доступ до диска | Автозапуск і розширення | Фонова активність програм | Програми | Дискова утиліта |
| `vi` | Cài đặt hệ thống | Quyền riêng tư & Bảo mật | Quyền truy cập đầy đủ vào ổ đĩa | Mục đăng nhập & Phần mở rộng | Hoạt động trong nền của ứng dụng | Ứng dụng | Tiện ích ổ đĩa |
| `zh-Hans` | 系统设置 | 隐私与安全 | 完全磁盘访问权限 | 登录项与扩展 | App后台活动 | 应用程序 | 磁盘工具 |
| `fa` | تنظیمات سیستم | حریم خصوصی و امنیت | دسترسی کامل به دیسک | موارد ورود و افزونه‌ها | فعالیت برنامه در پس‌زمینه | برنامه‌ها | ابزار دیسک |

### Standard actions

| Language | Cancel | OK | Continue | Done | Try Again | Quit | Close | Eject | Erase | Unmount | Download | Show in Finder |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `pl` | Anuluj | OK | Dalej | Gotowe | Spróbuj ponownie | Zakończ | Zamknij | Wysuń | Wymaż | Odmontuj | Pobierz | Pokaż w Finderze |
| `en` | Cancel | OK | Continue | Done | Try Again | Quit | Close | Eject | Erase | Unmount | Download | Show in Finder |
| `de` | Abbrechen | OK | Fortfahren | Fertig | Erneut versuchen | Beenden | Schließen | Auswerfen | Löschen | Deaktivieren | Laden | Im Finder anzeigen |
| `es` | Cancelar | Aceptar | Continuar | Listo | Reintentar | Salir | Cerrar | Expulsar | Borrar | Desmontar | Descargar | Mostrar en el Finder |
| `fr` | Annuler | OK | Continuer | Terminé | Réessayer | Quitter | Fermer | Éjecter | Effacer | Démonter | Télécharger | Afficher dans le Finder |
| `it` | Annulla | OK | Continua | Fine | Riprova | Esci | Chiudi | Espelli | Inizializza | Disattiva | Scarica | Mostra nel Finder |
| `ja` | キャンセル | OK | 続ける | 完了 | やり直す | 終了 | 閉じる | 取り出す | 消去 | マウント解除 | ダウンロード | Finderに表示 |
| `nl` | Annuleer | OK | Ga door | Gereed | Probeer opnieuw | Stop | Sluit | Verwijder | Wis | Deactiveer | Download | Toon in Finder |
| `pt-BR` | Cancelar | OK | Continuar | OK | Tentar Novamente | Encerrar | Fechar | Ejetar | Apagar | Desmontar | Baixar | Mostrar no Finder |
| `ru` | Отменить | ОК | Продолжить | Готово | Повторить | Завершить | Закрыть | Извлечь | Стереть | Отключить | Загрузить | Показать в Finder |
| `tr` | Vazgeç | Tamam | Sürdür | Bitti | Yeniden Dene | Çık | Kapat | Çıkar | Sil | Bağlantıyı Kes | İndir | Finder’da Göster |
| `uk` | Скасувати | OK | Продовжити | Готово | Спробувати ще раз | Завершити | Закрити | Вийняти | Стерти | Відмонтувати | Викачати | Показати у Finder |
| `vi` | Hủy | OK | Tiếp tục | Xong | Thử lại | Thoát | Đóng | Tháo | Xóa | Gỡ | Tải về | Hiển thị trong Finder |
| `zh-Hans` | 取消 | 好 | 继续 | 完成 | 重试 | 退出 | 关闭 | 推出 | 抹掉 | 卸载 | 下载 | 在访达中显示 |
| `fa` | لغو | تأیید | ادامه | انجام شد | تلاش دوباره | خروج | بستن | خارج کردن | پاک کردن | جدا کردن | دانلود | نمایش در Finder |

English uses American spelling, as in macOS ("canceled", "color").

"Quit" ends an app and "Close" closes a window; they are never interchangeable. Related forms of these verbs, such as "Wymuś wysunięcie" or "Odmontowuję nośnik USB…", use the same terms.

### macUSB terms

| Language | Helper tool | USB drive | Installer | Bootable installer | Disk image | Volume | Checksum | Diagnostic logs |
|---|---|---|---|---|---|---|---|---|
| `pl` | narzędzie pomocnicze | nośnik USB | instalator | instalator startowy | obraz dysku | wolumin | suma kontrolna | logi diagnostyczne |
| `en` | helper tool | USB drive | installer | bootable installer | disk image | volume | checksum | diagnostic logs |
| `de` | Hilfsprogramm | USB-Laufwerk | Installationsprogramm | startfähiges Installationsprogramm | Image | Volume | Prüfsumme | Diagnoseprotokolle |
| `es` | herramienta auxiliar | unidad USB | instalador | instalador de arranque | imagen de disco | volumen | suma de control | registros de diagnóstico |
| `fr` | outil auxiliaire | support USB | programme d’installation | programme d’installation démarrable | image disque | volume | somme de contrôle | journaux de diagnostic |
| `it` | strumento di supporto | unità USB | programma di installazione | programma di installazione avviabile | immagine disco | volume | checksum | log di diagnostica |
| `ja` | ヘルパーツール | USBドライブ | インストーラ | 起動可能なインストーラ | ディスクイメージ | ボリューム | チェックサム | 診断ログ |
| `nl` | hulpprogramma | USB-schijf | installatieprogramma | opstartbaar installatieprogramma | schijfkopie | volume | controlegetal | diagnoselogs |
| `pt-BR` | ferramenta auxiliar | unidade USB | instalador | instalador inicializável | imagem de disco | volume | soma de verificação | registros de diagnóstico |
| `ru` | вспомогательный инструмент | USB-накопитель | установщик | загружаемый установщик | образ диска | том | контрольная сумма | журналы диагностики |
| `tr` | yardımcı araç | USB sürücü | yükleyici | önyüklenebilir yükleyici | disk görüntüsü | disk bölümü | sağlama toplamı | tanılama günlükleri |
| `uk` | допоміжний інструмент | USB-накопичувач | інсталятор | завантажувальний інсталятор | образ диска | том | контрольна сума | журнали діагностики |
| `vi` | công cụ trợ giúp | ổ USB | trình cài đặt | trình cài đặt có thể khởi động | ảnh đĩa | ổ đĩa | tổng kiểm tra | nhật ký chẩn đoán |
| `zh-Hans` | 辅助工具 | USB 驱动器 | 安装器 | 可引导安装器 | 磁盘映像 | 宗卷 | 校验和 | 诊断日志 |
| `fa` | ابزار کمکی | درایو USB | نصب‌کننده | نصب‌کنندهٔ قابل راه‌اندازی | ایمیج دیسک | والیوم | چک‌سام | گزارش‌های عیب‌یابی |

### Menu and settings paths

- A path to an app command uses the exact localized menu title and command title from the app's catalogs in the same language, for example "Narzędzia → Napraw narzędzie pomocnicze" or "Tools → Repair Helper Tool". The path matches the menu where the command actually appears.
- A path to a macOS place uses the exact names from the table above, for example "Ustawienia systemowe → Prywatność i ochrona → Pełny dostęp do dysku".
- Steps are separated by `→`. Persian, a right-to-left language, uses `←`. Path elements are not put in quotation marks, except in Simplified Chinese, which quotes each element as macOS does (“工具”→“修复辅助工具”).
- Every path and every name of a macOS place, control, or dialog is verified against the app catalogs and the macOS localization of the same language before the text is changed. On a Mac, the system localizations are available in the `.loctable` and `.lproj` resources of the relevant system apps and frameworks.
- When an app menu title or command changes, every text that refers to it is updated in all languages in the same change.

## String Catalog Serialization Policy

Every `.xcstrings` catalog under `macUSB/Resources/` uses the target serialization format produced by Xcode. Translation work must not introduce a compact or partially sorted JSON style that Xcode will rewrite later.

Required format:

- use two spaces for every indentation level;
- use Xcode's spaced separator form, for example `"de" : {` and `"state" : "translated"`;
- keep every object member and every `stringUnit` field on its own line; never use compact inline localization objects such as `"de":{"stringUnit":...}`;
- keep entries in the `strings` dictionary in Xcode's deterministic, case-insensitive natural catalog order instead of prepending or appending a block outside its sorted position; symbols are ordered before text, and semantic keys are collated with the surrounding source strings;
- keep locale identifiers inside `localizations` in lexicographic order, for example `de`, `en`, `es`, `fa`, `fr`, `it`, `ja`, `nl`, `pl`, `pt-BR`, `ru`, `tr`, `uk`, `vi`, `zh-Hans` for the complete supported set;
- preserve Xcode's schema property order and top-level order: `sourceLanguage`, `strings`, then `version`;
- do not substitute code-point sorting or run a general-purpose JSON formatter whose output differs from Xcode serialization.

If a live key is intentionally resolved through dynamic presentation indirection and therefore cannot be found by automatic string extraction, mark it with `"extractionState" : "manual"` in the same Xcode serialization style. Do not leave an actively used key marked as `stale` merely because extraction cannot see the dynamic reference.

Before finishing translation work, verify that opening or saving the catalog in Xcode does not produce a formatting-only diff and separately review any extraction-state changes as semantic metadata changes.

## Update Trigger

Update when catalog ownership, table selection, localization source policy, key strategy, copy style, terminology, menu or settings paths, catalog serialization, extraction-state handling, or language coverage behavior changes.
