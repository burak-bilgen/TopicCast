import Foundation

struct Preset: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let subtitle: String
    let topic: String
    let symbol: String
}

struct PresetCategory: Identifiable {
    var id: String { name }
    let name: String
    let presets: [Preset]
    var modes: Set<ListenMode> = Set(ListenMode.allCases)
}

enum PresetLibrary {
    static let categories: [PresetCategory] = [
        PresetCategory(name: "History", presets: [
            Preset(title: "The Fall of Rome", subtitle: "A long, gentle decline", topic: "the slow decline of the Western Roman Empire", symbol: "building.columns"),
            Preset(title: "The Silk Road", subtitle: "Caravans and quiet cities", topic: "life along the Silk Road: caravans, oases and markets", symbol: "map"),
            Preset(title: "Medieval Monasteries", subtitle: "Candlelight and manuscripts", topic: "daily life in a medieval monastery: scribes, gardens and bells", symbol: "book.closed"),
            Preset(title: "Ancient Egypt", subtitle: "The Nile through the seasons", topic: "the Nile river and everyday life in ancient Egypt", symbol: "sun.max"),
            Preset(title: "The Library of Alexandria", subtitle: "Scrolls and lamplight", topic: "the Great Library of Alexandria and the scholars who worked there", symbol: "books.vertical"),
            Preset(title: "Viking Winters", subtitle: "Longhouses and firelight", topic: "a winter in a Viking longhouse: fires, stories and the long dark", symbol: "snowflake"),
            Preset(title: "Polynesian Voyagers", subtitle: "Navigating by the stars", topic: "Polynesian navigators crossing the Pacific by stars, swells and birds", symbol: "sailboat")
        ]),
        PresetCategory(name: "Science", presets: [
            Preset(title: "The Deep Ocean", subtitle: "Down past the light", topic: "the deep ocean, from the sunlit surface to the quiet abyss", symbol: "water.waves"),
            Preset(title: "How Stars Are Born", subtitle: "Clouds of dust and time", topic: "how stars form in slow clouds of gas and dust", symbol: "sparkles"),
            Preset(title: "The Human Heart", subtitle: "A steady rhythm", topic: "the human heart and its steady rhythm through a lifetime", symbol: "heart"),
            Preset(title: "Forests Underground", subtitle: "Roots and fungal networks", topic: "the hidden network of roots and fungi beneath a forest", symbol: "leaf"),
            Preset(title: "The Moon", subtitle: "Tides and silver light", topic: "the Moon: its phases, its craters and its pull on the tides", symbol: "moon.stars"),
            Preset(title: "Glaciers", subtitle: "Ice that moves like time", topic: "glaciers: how snow becomes ice and slowly carves valleys", symbol: "mountain.2"),
            Preset(title: "How Rain Is Made", subtitle: "From sea to cloud to field", topic: "the water cycle, following a single raindrop from sea to cloud to soil", symbol: "cloud.rain")
        ]),
        PresetCategory(name: "Quiet places", presets: [
            Preset(title: "A Lighthouse at Night", subtitle: "Storms and tea", topic: "a quiet night in a lighthouse on a rocky coast", symbol: "light.beacon.max"),
            Preset(title: "A Cabin in the Snow", subtitle: "Wood smoke and silence", topic: "a small wooden cabin in a snowy pine forest", symbol: "house"),
            Preset(title: "A Japanese Garden", subtitle: "Moss, stone and water", topic: "a Japanese garden: moss, stone lanterns, koi ponds and raked gravel", symbol: "circle.dotted"),
            Preset(title: "The Scottish Highlands", subtitle: "Heather and low cloud", topic: "a slow walk through the Scottish Highlands in autumn", symbol: "mountain.2.fill"),
            Preset(title: "A Tuscan Village", subtitle: "Cypress and golden hills", topic: "a sleepy Tuscan hill village at dusk: stone streets, cypress trees and bells", symbol: "building.2"),
            Preset(title: "An Old Bookshop", subtitle: "Dust, paper and rain", topic: "an old second-hand bookshop on a rainy evening", symbol: "book"),
            Preset(title: "A Desert at Night", subtitle: "Dunes and a sky full of stars", topic: "a desert night: cooling sand, silent dunes and a sky full of stars", symbol: "moon.dust")
        ], modes: [.sleep, .unwind]),
        PresetCategory(name: "Journeys", presets: [
            Preset(title: "Night Train Across Europe", subtitle: "Rain on the window", topic: "a slow night train journey across Europe", symbol: "tram"),
            Preset(title: "A River Boat", subtitle: "Drifting through morning mist", topic: "a slow river boat drifting through misty countryside", symbol: "ferry"),
            Preset(title: "Sailing at Dusk", subtitle: "Creaking wood and soft wind", topic: "a small sailing boat drifting on a calm sea at dusk", symbol: "sailboat.fill"),
            Preset(title: "The Trans-Siberian", subtitle: "Birch forests and samovars", topic: "the Trans-Siberian railway through birch forests and snowy plains", symbol: "train.side.front.car"),
            Preset(title: "A Hot Air Balloon", subtitle: "Floating over quiet fields", topic: "a hot air balloon drifting slowly over quiet fields at sunrise", symbol: "balloon"),
            Preset(title: "A Caravan Under the Stars", subtitle: "Camels and campfires", topic: "a desert caravan travelling slowly through a starry night", symbol: "star")
        ]),
        PresetCategory(name: "Slow crafts", presets: [
            Preset(title: "The Potter's Wheel", subtitle: "Clay turning in the hands", topic: "how a potter shapes, glazes and fires clay, step by step", symbol: "cup.and.saucer"),
            Preset(title: "Making Bread", subtitle: "Flour, patience and warmth", topic: "making bread slowly by hand: flour, water, yeast and a warm oven", symbol: "oven"),
            Preset(title: "A Beekeeper's Day", subtitle: "Honey and humming hives", topic: "a beekeeper tending hives through a warm summer day", symbol: "hexagon"),
            Preset(title: "Weaving a Rug", subtitle: "Thread over thread", topic: "weaving a woolen rug on a wooden loom, one row at a time", symbol: "square.grid.3x3"),
            Preset(title: "A Tea Ceremony", subtitle: "Steam and stillness", topic: "a quiet tea ceremony: water, leaves, steam and silence", symbol: "mug"),
            Preset(title: "Tending a Garden", subtitle: "Seeds, soil and seasons", topic: "tending a small garden through the four seasons", symbol: "camera.macro")
        ], modes: [.sleep, .unwind]),
        PresetCategory(name: "Mind and meaning", presets: [
            Preset(title: "Why We Dream", subtitle: "Gentle theories", topic: "why we dream and the gentle theories about sleeping minds", symbol: "cloud.moon"),
            Preset(title: "Zen Gardens", subtitle: "Raked sand and stillness", topic: "the philosophy and daily care of Zen rock gardens", symbol: "leaf.circle"),
            Preset(title: "The Stoics", subtitle: "Calm minds in hard times", topic: "the Stoic philosophers and their calm daily practices", symbol: "figure.mind.and.body"),
            Preset(title: "How Memory Works", subtitle: "Echoes and quiet rooms", topic: "how memories form, fade and return, told as a walk through a quiet house", symbol: "brain.head.profile"),
            Preset(title: "The History of Lullabies", subtitle: "Songs across the world", topic: "the history of lullabies and how mothers sang children to sleep around the world", symbol: "music.note")
        ], modes: [.sleep, .unwind]),
        PresetCategory(name: "Animals and nature", presets: [
            Preset(title: "Whales", subtitle: "Songs in the deep", topic: "whales: their songs, migrations and quiet lives in the deep ocean", symbol: "fish"),
            Preset(title: "Owls at Night", subtitle: "Silent wings", topic: "owls hunting silently in a night forest", symbol: "bird"),
            Preset(title: "A Coral Reef", subtitle: "Slow colors in warm water", topic: "a coral reef at dawn and the slow life that fills it", symbol: "tortoise"),
            Preset(title: "Migrating Cranes", subtitle: "Long journeys on wide wings", topic: "cranes migrating thousands of miles across rivers and wetlands", symbol: "bird.fill"),
            Preset(title: "A Meadow in Summer", subtitle: "Grass, bees and warm wind", topic: "a wildflower meadow on a warm summer evening", symbol: "sun.haze")
        ])
        ,
        PresetCategory(name: "Wonders and mysteries", presets: [
            Preset(title: "Machu Picchu", subtitle: "A city in the clouds", topic: "Machu Picchu and the Inca who built it", symbol: "mountain.2"),
            Preset(title: "The Great Barrier Reef", subtitle: "The largest living structure", topic: "the Great Barrier Reef", symbol: "tortoise"),
            Preset(title: "Stonehenge", subtitle: "Stones and sky", topic: "Stonehenge and how it may have been built", symbol: "circle.grid.cross"),
            Preset(title: "The Northern Lights", subtitle: "Why the sky glows", topic: "the aurora borealis and what causes it", symbol: "sparkles"),
            Preset(title: "Mount Everest", subtitle: "The roof of the world", topic: "Mount Everest and the people who climb it", symbol: "mountain.2.fill"),
            Preset(title: "The Amazon", subtitle: "The world's great rainforest", topic: "the Amazon rainforest", symbol: "leaf")
        ], modes: [.walk]),
        PresetCategory(name: "Brilliant minds", presets: [
            Preset(title: "Leonardo da Vinci", subtitle: "Curiosity without limits", topic: "Leonardo da Vinci", symbol: "paintpalette"),
            Preset(title: "Marie Curie", subtitle: "A life in science", topic: "Marie Curie", symbol: "atom"),
            Preset(title: "Ada Lovelace", subtitle: "The first programmer", topic: "Ada Lovelace", symbol: "function"),
            Preset(title: "Nikola Tesla", subtitle: "Electricity and ideas", topic: "Nikola Tesla", symbol: "bolt"),
            Preset(title: "Mozart", subtitle: "Music from a young mind", topic: "Wolfgang Amadeus Mozart", symbol: "music.note"),
            Preset(title: "Cleopatra", subtitle: "The last pharaoh", topic: "Cleopatra VII of Egypt", symbol: "crown")
        ], modes: [.walk, .unwind]),
        PresetCategory(name: "How the world works", presets: [
            Preset(title: "How Bridges Stand", subtitle: "Forces made visible", topic: "how bridges are designed and built", symbol: "road.lanes"),
            Preset(title: "The Internet", subtitle: "Cables under the sea", topic: "how the internet works, from undersea cables to your phone", symbol: "network"),
            Preset(title: "Coffee", subtitle: "From bean to cup", topic: "the history and making of coffee", symbol: "cup.and.saucer"),
            Preset(title: "How Flight Works", subtitle: "Wings, lift and air", topic: "how airplanes fly", symbol: "airplane"),
            Preset(title: "The History of Money", subtitle: "From shells to cards", topic: "the history of money", symbol: "banknote"),
            Preset(title: "Volcanoes", subtitle: "Fire beneath the ground", topic: "how volcanoes form and erupt", symbol: "flame")
        ], modes: [.walk]),
        PresetCategory(name: "Cities worth knowing", presets: [
            Preset(title: "Istanbul", subtitle: "Between two continents", topic: "Istanbul and its long history", symbol: "building.columns"),
            Preset(title: "Venice", subtitle: "A city on water", topic: "Venice and its canals", symbol: "ferry"),
            Preset(title: "Kyoto", subtitle: "Temples and tradition", topic: "Kyoto, the old capital of Japan", symbol: "tree"),
            Preset(title: "Rome", subtitle: "Layers of centuries", topic: "the city of Rome", symbol: "building.2"),
            Preset(title: "Lisbon", subtitle: "Hills, tiles and trams", topic: "Lisbon", symbol: "tram")
        ], modes: [.walk])
    ]

    static func categories(for mode: ListenMode) -> [PresetCategory] {
        categories.filter { $0.modes.contains(mode) }
    }

    /// All topics of a mode, for "Surprise me".
    static func allPresets(for mode: ListenMode) -> [Preset] { categories(for: mode).flatMap(\.presets) }

    static var allPresets: [Preset] { categories.flatMap(\.presets) }
}
