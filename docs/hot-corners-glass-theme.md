# Прозрачная тема (Liquid Glass) для карточек в углах экрана — Hot Corners

Документ описывает, как перенести тему «Прозрачная» из Uvula в Hot Corners
(`~/Work/Projects/My/hot-corners-macos`). В Uvula тема уже работает:
`Sources/Uvula/IslandTheme.swift`, коммиты `d9f10a0`, `1b62966`, `edf5cf2`.

---

## 1. Что должно получиться

Сейчас карточка в углу — чёрный (или светлый) квадрат 96×96 pt. 20 % квадрата уходит
за край экрана, на экране видно 80 %. Скруглён только видимый внутренний угол (радиус
27.92 pt), остальные три угла спрятаны за краем. В центре иконка приложения.

В прозрачной теме:

1. **У физического угла экрана — 100 % чёрного.** Это аналог выреза под камеру у острова:
   карточка «вырастает» из чёрного скругления дисплея и сливается с ним.
2. **Дальше от угла, к центру экрана, — плавный переход в 0 % чёрного.** Под чёрным слоем
   лежит системное стекло Liquid Glass, поэтому видимый угол карточки — чистое матовое стекло.
3. **Градиент плавный, без ступенек и видимых границ.** Кривая smoothstep: она плоская на
   обоих концах, поэтому нет ни шва у угла, ни ступеньки на выходе. Используется 48+ стопов.
4. Иконка лежит поверх, как сейчас.

```
 физический угол экрана
 ●━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━  край экрана
 ┃█████▓▓▓▒▒▒░░░  ·  ·
 ┃████▓▓▒▒▒░░░  ·  ·          █ 100 % чёрного (радиус скругления дисплея)
 ┃███▓▓▒▒░░░ ·  ·             ▓▒░ smoothstep-переход
 ┃▓▓▓▒▒░░  ·  ·               ·  чистое стекло
 ┃▒▒▒░░ ·  ·       ╮
 ┃░░  ·  ·         │  ← видимый скруглённый угол карточки
 ┃ ·  ·  ·  ·  ·  ╯
 край экрана
```

Почему градиент **радиальный**, а не линейный, как у острова: у острова чёрная зона — это
горизонтальная полоса выреза, отсюда линейный градиент сверху вниз. У карточки чёрная зона —
это скругление дисплея вокруг точки угла. Поэтому градиент идёт кругами от физического угла
экрана к видимому углу карточки.

---

## 2. Слои карточки (снизу вверх)

| # | Слой | Реализация |
|---|------|------------|
| 1 | Стекло | SwiftUI `Color.clear.glassEffect(.clear, in: cardShape)` (macOS 26+) |
| 2 | Чёрный радиальный градиент | `RadialGradient` с 50 стопами, обрезанный по `cardShape` |
| 3 | Иконка | существующий `iconClip` + `iconView` без изменений |

Чего в прозрачной теме быть **не должно**:

- обводки `separatorColor` у `shapeLayer`: у стекла есть собственный световой ободок;
- оконной тени (`hasShadow`): тень окна считается по альфе контента и вокруг
  полупрозрачного стекла даёт грязный ореол. У стекла есть своя мягкая тень.

---

## 3. Геометрия градиента

Все величины в pt, `scale = SettingsStore.shared.cardScale`.

| Величина | Формула | При scale = 1 |
|---|---|---|
| Сторона карточки `size` | `96 * scale` | 96 |
| Доля на экране `visibleFraction` | `0.8` | 0.8 |
| Видимая сторона `v` | `size * visibleFraction` | 76.8 |
| Скрытая доля `h` | `1 - visibleFraction` | 0.2 |
| Радиус видимого угла `rv` | `27.92 * scale` | 27.92 |
| Радиус скругления дисплея `R` | `ScreenCornerMask.topCornerRadius(of: screen)` | зависит от экрана (на ноутбуках с вырезом есть запасное значение 20) |

**Центр градиента** — физический угол экрана в координатах карточки. В SwiftUI ось Y
направлена вниз, `UnitPoint`:

| `Corner` | центр |
|---|---|
| `.topLeft` | `(h, h)` |
| `.topRight` | `(1 - h, h)` |
| `.bottomLeft` | `(h, 1 - h)` |
| `.bottomRight` | `(1 - h, 1 - h)` |

**Конечный радиус** — расстояние от физического угла до вершины видимого скругления,
дальше всё прозрачно:

```
endRadius = v·√2 − rv·(√2 − 1)        // при scale 1: 108.6 − 11.6 ≈ 97 pt
```

**Чёрная зона:** сплошной чёрный до `blackRadius = min(max(R, 12 * scale), endRadius * 0.45)`.
Значение `R` покрывает видимый «срез» скругления дисплея. Нижняя граница 12 pt нужна для
экранов без скругления (внешний монитор). Верхняя граница не даёт чёрному съесть всю карточку
на дисплеях с большим радиусом.

**Кривая:** от `blackRadius` до `endRadius`, `opacity = 1 − smoothstep(t)`, где
`smoothstep(t) = t²·(3 − 2t)`.

---

## 4. Код

### 4.1. Тема в настройках — `SettingsStore.swift`

```swift
enum CardTheme: String, CaseIterable {
    case light
    case dark
    case glass

    var title: String {
        switch self {
        case .light: return "Light"
        case .dark: return "Dark"
        case .glass: return "Transparent"
        }
    }

    /// Glass needs macOS 26 (Liquid Glass); older systems don't offer it.
    static var available: [CardTheme] {
        if #available(macOS 26.0, *) { return allCases }
        return [.light, .dark]
    }
}
```

Если в `UserDefaults` сохранено `glass`, а система старше macOS 26, при чтении темы
подставлять `.dark`. В `SettingsView` пикер строить по `CardTheme.available` вместо
`allCases`.

### 4.2. Фон карточки — новый файл `GlassCardBackground.swift`

```swift
import SwiftUI

/// Liquid-glass background of a corner card: pitch black at the physical screen corner,
/// fading to clear glass towards the card's visible rounded corner.
@available(macOS 26.0, *)
struct GlassCardBackground: View {
    let corner: Corner
    let size: CGFloat
    let visibleFraction: CGFloat
    /// Radius of the three corners hidden past the screen edges.
    let hiddenCornerRadius: CGFloat
    /// Radius of the one corner that is fully on-screen.
    let visibleCornerRadius: CGFloat
    /// Radius the display itself is rounded with (`ScreenCornerMask.topCornerRadius`).
    let screenCornerRadius: CGFloat

    var body: some View {
        let shape = cardShape
        ZStack {
            Color.clear.glassEffect(.clear, in: shape)
            // An overlay never sizes its base: the gradient cannot stretch the card.
            Color.clear
                .overlay { Rectangle().fill(fade) }
                .clipShape(shape)
        }
        .environment(\.colorScheme, .dark)
    }

    // MARK: Shape

    /// Same outline as `CornerPreviewView.cardPath`: only the on-screen corner is large.
    private var cardShape: UnevenRoundedRectangle {
        let small = hiddenCornerRadius
        let big = visibleCornerRadius
        let radii: RectangleCornerRadii
        switch corner {
        case .topLeft:     radii = .init(topLeading: small, bottomLeading: small, bottomTrailing: big, topTrailing: small)
        case .topRight:    radii = .init(topLeading: small, bottomLeading: big, bottomTrailing: small, topTrailing: small)
        case .bottomLeft:  radii = .init(topLeading: small, bottomLeading: small, bottomTrailing: small, topTrailing: big)
        case .bottomRight: radii = .init(topLeading: big, bottomLeading: small, bottomTrailing: small, topTrailing: small)
        }
        return UnevenRoundedRectangle(cornerRadii: radii, style: .circular)
    }

    // MARK: Fade

    /// The physical screen corner, in the card's unit space (SwiftUI: y grows downwards).
    private var center: UnitPoint {
        let h = 1 - visibleFraction
        switch corner {
        case .topLeft: return UnitPoint(x: h, y: h)
        case .topRight: return UnitPoint(x: 1 - h, y: h)
        case .bottomLeft: return UnitPoint(x: h, y: 1 - h)
        case .bottomRight: return UnitPoint(x: 1 - h, y: 1 - h)
        }
    }

    /// From the physical corner to the apex of the visible rounded corner.
    private var endRadius: CGFloat {
        let visible = size * visibleFraction
        return visible * 2.squareRoot() - visibleCornerRadius * (2.squareRoot() - 1)
    }

    /// Pitch black over the display's own rounding, then smoothstep to clear: flat at both
    /// ends, so neither shows a seam; 48 samples so the curve has no kinks or bands.
    private var fade: RadialGradient {
        let end = max(endRadius, 1)
        let scale = size / 96
        let black = min(max(screenCornerRadius, 12 * scale), end * 0.45)
        let start = Double(black / end)
        let samples = 48
        var stops = [Gradient.Stop(color: .black, location: 0)]
        for i in 0...samples {
            let t = Double(i) / Double(samples)
            let eased = t * t * (3 - 2 * t)
            stops.append(Gradient.Stop(
                color: .black.opacity(1 - eased),
                location: start + (1 - start) * t
            ))
        }
        return RadialGradient(stops: stops, center: center, startRadius: 0, endRadius: end)
    }
}
```

### 4.3. Встраивание в `CornerPreviewView` (AppKit)

Карточка нарисована на AppKit (`CAShapeLayer`), а стекло — это SwiftUI. Поэтому фон
кладётся через `NSHostingView`, который **пропускает клики** сквозь себя: клик должен
дойти до `CornerPreviewView.mouseDown`, который вызывает `onConfirm`.

```swift
/// SwiftUI background that never takes the mouse: clicks fall through to the card view.
private final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
```

В `CornerPreviewView.init` **до** `addSubview(iconClip)`:

```swift
if SettingsStore.shared.cardTheme == .glass, #available(macOS 26.0, *) {
    let background = PassthroughHostingView(rootView: GlassCardBackground(
        corner: corner,
        size: frame.width,
        visibleFraction: 0.8,                 // the panel's visibleFraction
        hiddenCornerRadius: cornerRadius,
        visibleCornerRadius: visibleCornerRadius,
        screenCornerRadius: screenCornerRadius
    ))
    background.frame = bounds
    background.autoresizingMask = [.width, .height]
    addSubview(background)
} else {
    layer?.addSublayer(shapeLayer)   // existing light/dark path
    updateFill()
}
```

Что ещё нужно сделать:

- **Передать `screenCornerRadius` в карточку.** В `CornerMonitor` (там, где строится
  `CornerPreviewPanel(corner:icon:screenFrame:)`, строка ~77) экран уже известен:
  посчитать `ScreenCornerMask.topCornerRadius(of: screen)` и пробросить новым параметром
  через `CornerPreviewPanel.init` в `CornerPreviewView.init`.
- **`visibleFraction`** сейчас приватное поле панели. Его надо передать во view или вынести
  в `static let`, чтобы не дублировать 0.8.
- **В `CornerPreviewPanel.init`:** `hasShadow = SettingsStore.shared.cardTheme != .glass`.
- **`layout()`** трогает `shapeLayer`. В теме стекла слой не добавлен, это безопасно,
  но можно обернуть в проверку.

---

## 5. Грабли, на которые уже наступили в Uvula

1. **Слой градиента не должен задавать размер контейнеру.** В острове градиент сначала
   был `Rectangle().frame(height: X).frame(maxHeight: .infinity)`. Гибкий frame без
   `minHeight` берёт высоту ребёнка, а не предложенную, поэтому маска растягивалась, и
   под свёрнутым островом висела серая полоса. Правильно: `Color.clear.overlay { … }.clipShape(shape)`,
   так и сделано в коде выше. Если градиент когда-нибудь станет больше карточки (например,
   анимация размера), не меняйте эту конструкцию.
2. **Размытие системного стекла не настраивается.** На macOS 27 `Glass.clear`,
   `Glass.regular` и `NSGlassEffectView` (`.clear`/`.regular`) дают практически одинаковое
   сильное матовое размытие, и радиус задать нельзя. Это нормально, так и задумано.
3. **Вариант «полностью прозрачный фон + элементы-капли» (как в Пункте управления)
   пробовали, и он не понравился.** Нужен именно матовый Liquid Glass под чёрным градиентом.
   Самописное стекло без размытия (полупрозрачная заливка + блик) тоже отбраковано: слишком
   прозрачное, содержимое теряется.
4. **`NSGlassEffectView` здесь не подходит:** у него один `cornerRadius` на все углы, а у
   карточки видимый угол 27.92 pt и спрятанные 10 pt. Единый радиус 28 pt «прорежет» края
   у кромки экрана, потому что за край уходит только ~19 pt. Поэтому используется SwiftUI
   `glassEffect(in: UnevenRoundedRectangle)`.
5. **Компилятор (Swift 6.4, CLT):**
   - `Glass.clear.tint(cond ? .white.opacity(x) : nil)` валит вывод типов
     («failed to produce diagnostic»). Нужно объявить `let tint: Color? = …` отдельно.
   - `strokeBorder` требует `InsettableShape`, а не `Shape`.
   - Статические **хранимые** свойства в дженерик-типе запрещены, используйте `static var x: T { … }`.
6. **Не смешивайте цвета через `NSColor.blended(withFraction:of:)`.** Это уже известный баг
   этого приложения (возвращает `nil` → нет заливки). В теме стекла подсветку при наведении,
   если она нужна, делайте через `Glass.clear.tint(Color.accentColor.opacity(0.25))`, а не через
   смешивание `NSColor`.
7. **`.environment(\.colorScheme, .dark)` обязателен.** Иначе в светлой системной теме стекло
   тонируется в светлое и спорит с чёрным градиентом.

---

## 6. Как проверить

Пошагово по `CLAUDE.md` этого репо: `cliclick` + `screencapture` + кроп.

1. Пересобрать и переустановить (`./build.sh` → замена `/Applications/Hot Corners.app`).
2. Settings → Card theme → **Transparent**.
3. Для **каждого из четырёх углов**: `cliclick m:700,500` → `cliclick m:<угол>` → `sleep 0.6`
   → `screencapture -x` → кроп 500×500 у угла. Координаты углов на 1512×982:
   `1,1` · `1511,1` · `1,981` · `1511,981`.
4. Проверить на скриншотах:
   - у самого угла экрана нет «просвета»: чёрный стыкуется со скруглением дисплея;
   - переход плавный, без ступенек и кольцевых полос;
   - видимый скруглённый угол — чистое стекло без чёрного;
   - нет серого ореола (оконной тени) и серой обводки.
5. Повторить на **светлых и тёмных обоях**, при `cardScale` на минимуме и максимуме, с
   `roundBottomCorners` вкл/выкл: нижние чёрные клинья должны продолжать градиент без шва.
6. Курсор **на карточке** (hover-состояние, см. баг из `CLAUDE.md`) и клик: приложение
   запускается. Это проверка `PassthroughHostingView`.
7. Анимации появления/скрытия (0.28 / 0.22 с): стекло едет вместе с окном без мерцания.
8. Темы Light и Dark выглядят как раньше.
