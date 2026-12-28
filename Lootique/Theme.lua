local _, addon = ...

-- Shared palette, fonts and widgets for the Lootique window. Every view builds from these pieces.
local theme = {}
addon.theme = theme

-- Themes. Every colour the window uses has a name, and each theme gives every name a value. Ledger is the
-- original look; the others swap the bright parchment for calmer surfaces. A theme is picked in Settings and
-- applied once at login, before any frame is built (frames keep the colours they were made with).
local PALETTES = {
    ledger = {
        accent = "#FFD100", border = "#8C7A5B", window = "#3A3431", panel = "#574738", divider = "#7D6650",
        field = "#2E2926", text = "#F4EAD5", secondary = "#CBBB9E", buttonTop = "#B0302C", buttonBottom = "#6A1616",
        active = "#7A2228", tab = "#3D3331", columnHeader = "#6C3836", saved = "#1E5A28", check = "#3EE63A",
        glow = { "#FFD100", 0.14 }, highlight = { "#FFFFFF", 0.08 },
        -- Item rows are parchment with dark ink.
        row = "#EECE9D", rowStripe = "#E3C08B", rowDivider = "#B8956A", rowHighlight = { "#8B1D1D", 0.10 },
        rowText = "#3B2414", rowSecondary = "#6E4F33", rowField = "#F8E6C2", chipBorder = "#A27C4E",
        rowRule = { "#9E2B25", 0.35 }, branch = { "#9E2B25", 0.45 }, groupRule = { "#9E2B25", 0.7 },
        headerRule = { "#9E2B25", 0.3 },
        -- Ledger scroll: wooden rollers, parchment bars, red ink.
        woodDark = "#24140A", woodLight = "#8A5C35", capDark = "#5A400E", capLight = "#F0D488", paperBar = "#EBCB94",
        headerBand = "#EBC37F", ink = "#9E2B25", inkHeading = "#8E2A1C", rollerText = "#EED9B4",
        rollerMuted = "#CBBB9E", rollerLabel = "#F4EAD5", wordmark = "#FFD100",
        sidebarTop = "#4E3A29", sidebarBottom = "#35261A", sidebarEdge = "#8A6A3A", sidebarMargin = "#8A6A3A",
        -- Group headers in the side panels: the name, its band and the rule under it.
        sidebarHeading = "#FFD100", sidebarBand = { "#1E120A", 0.45 }, sidebarRule = { "#FFD100", 0.45 },
        numeral = "#D9A45A", columnText = "#F4EAD5", columnAccent = "#FFD100", columnRule = "#24140A",
        columnDivider = { "#F4EAD5", 0.25 },
        -- Stamps, item names by quality, and stat tags by family.
        stampBisFill = "#9E2B25", stampBisText = "#EECE9D", stampGreat = "#9E2B25", stampGood = "#7A4A22",
        stampOkay = "#6E5A44", stampPvp = "#2E4A66", stampPvpText = "#EECE9D",
        quality0 = "#5E5E5E", quality1 = "#3B2414", quality2 = "#167A00", quality3 = "#0050B0", quality4 = "#7A2FB0",
        quality5 = "#B85A00",
        tagCaster = "#1F4E8C", tagPhysical = "#8E2A1C", tagTank = "#6B4A1E", tagEffect = "#2E6B2E", tagFire = "#B3360C",
        tagFrost = "#1D6FA5", tagNature = "#2F7D1C", tagShadow = "#5A2A8A", tagArcane = "#9A237F", tagAll = "#8A6410",
        tagDefault = "#3B2414", tagDot = "#8C7660",
        skillOrange = "#CC5C0A", skillYellow = "#997800", skillGreen = "#26801F", skillGrey = "#736B66",
        standingRed = "#B3211A", standingOrange = "#BF4D0D", standingYellow = "#8C7300", standingGreen = "#26801F",
        reqLevel = "#B3241C",
        barLabel = "#9E2B25", barCheck = "#9E2B25",
        -- Standings on the dark side panels; the ones above are for the parchment.
        sideRed = "#FFB3A2", sideOrange = "#FABD80", sideYellow = "#F0D470", sideGreen = "#A6DE84",
        style = { grain = true, shine = true, caps = true, doubleRule = true, numerals = "roman", labelShadow = 0.6,
            boldStamps = true, darkDialogs = true },
    },
    slate = {
        accent = "#E8C25A", border = "#2F3A48", window = "#171D25", panel = "#171D25", divider = "#2F3A48",
        field = "#0E1319", text = "#E4E9EF", secondary = "#93A0B0", buttonTop = "#2B3645", buttonBottom = "#202935",
        active = "#28333F", tab = "#1A212A", columnHeader = "#263342", saved = "#1D3526", check = "#3FA35B",
        glow = { "#E8C25A", 0.10 }, highlight = { "#FFFFFF", 0.05 },
        row = "#1D252F", rowStripe = "#232C38", rowDivider = "#2D3846", rowHighlight = { "#FFFFFF", 0.04 },
        rowText = "#E4E9EF", rowSecondary = "#93A0B0", rowField = "#263140", chipBorder = "#E8C25A",
        rowRule = { "#2D3846", 0.6 }, branch = { "#E8C25A", 0.45 }, groupRule = { "#3D4B5C", 1 },
        headerRule = { "#2F3A48", 1 },
        woodDark = "#1A212B", woodLight = "#1A212B", capDark = "#1A212B", capLight = "#1A212B", paperBar = "#1A212B",
        headerBand = "#171D25", ink = "#E8C25A", inkHeading = "#F1F3F5", rollerText = "#A0ADBC",
        rollerMuted = "#8593A3", rollerLabel = "#CBD5E0", wordmark = "#E8C25A", rollerEdge = "#2F3A48",
        sidebarTop = "#0E1319", sidebarBottom = "#0E1319", sidebarEdge = "#2F3A48", sidebarMargin = { "#2F3A48", 0 },
        sidebarHeading = "#E8C25A", sidebarBand = { "#E4E9EF", 0.1 }, sidebarRule = { "#E8C25A", 0.45 },
        numeral = "#8E9DAE", columnText = "#A5B3C3", columnAccent = "#E8C25A", columnRule = "#2F3A48",
        columnDivider = { "#93A0B0", 0.25 },
        stampBisFill = "#E8C25A", stampBisText = "#1B1E22", stampGreat = "#E8C25A", stampGood = "#A3B0BF",
        stampOkay = "#8997A7", stampPvp = "#7FAEE6", stampPvpText = "#111316",
        quality0 = "#9D9D9D", quality1 = "#E4E9EF", quality2 = "#4CD137", quality3 = "#4A9BFF", quality4 = "#B77CF5",
        quality5 = "#FF9A3D",
        tagCaster = "#7FAEE6", tagPhysical = "#E5917F", tagTank = "#CDA874", tagEffect = "#7CC48A", tagFire = "#FF8A5C",
        tagFrost = "#6FC3FF", tagNature = "#7CD46A", tagShadow = "#B58CF0", tagArcane = "#F08CD8", tagAll = "#E2C16B",
        tagDefault = "#E4E9EF", tagDot = "#5C6A7A",
        skillOrange = "#FF8040", skillYellow = "#F2D35A", skillGreen = "#5FCF5F", skillGrey = "#9A9A9A",
        standingRed = "#FF6B5B", standingOrange = "#FF9A4A", standingYellow = "#E8C85A", standingGreen = "#5FCF5F",
        reqLevel = "#FF6B5B",
        barLabel = "#8593A3", barCheck = "#CBD5E0",
        style = { grain = false, shine = false, caps = false, doubleRule = false, numerals = "arabic", labelShadow = 0,
            boldStamps = false, darkDialogs = true },
    },
    midnight = {
        accent = "#E9C46A", border = "#5C4630", window = "#1E1712", panel = "#1E1712", divider = "#4A3A2A",
        field = "#140F0B", text = "#EADBC0", secondary = "#B3A184", buttonTop = "#8E2A24", buttonBottom = "#541412",
        active = "#5A1C1C", tab = "#2A2018", columnHeader = "#4A2422", saved = "#1E4227", check = "#5CC46A",
        glow = { "#E9C46A", 0.12 }, highlight = { "#FFFFFF", 0.06 },
        row = "#2A221B", rowStripe = "#2E261E", rowDivider = "#3B3026", rowHighlight = { "#E9C46A", 0.06 },
        rowText = "#EADBC0", rowSecondary = "#AE9D80", rowField = "#3A3129", chipBorder = "#C9A24F",
        rowRule = { "#C9A24F", 0.14 }, branch = { "#C9A24F", 0.45 }, groupRule = { "#C9A24F", 0.45 },
        headerRule = { "#C9A24F", 0.25 },
        woodDark = "#140C07", woodLight = "#4E341F", capDark = "#4A3510", capLight = "#C9A24F", paperBar = "#271E17",
        headerBand = "#33281E", ink = "#C9A24F", inkHeading = "#E9C46A", rollerText = "#D9C6A3",
        rollerMuted = "#B3A184", rollerLabel = "#E6D7BA", wordmark = "#E9C46A",
        sidebarTop = "#1C1510", sidebarBottom = "#140F0B", sidebarEdge = "#5C4630", sidebarMargin = "#5C4630",
        sidebarHeading = "#E9C46A", sidebarBand = { "#EADBC0", 0.1 }, sidebarRule = { "#E9C46A", 0.45 },
        numeral = "#B8894A", columnText = "#EADBC0", columnAccent = "#E9C46A", columnRule = "#120C08",
        columnDivider = { "#EADBC0", 0.2 },
        stampBisFill = "#8E2A1C", stampBisLine = "#C9A24F", stampBisText = "#F4E3C3", stampGreat = "#D4AE5A",
        stampGood = "#A8977B", stampOkay = "#8C7C64", stampPvp = "#3A5C80", stampPvpText = "#E6EEF6",
        quality0 = "#9D9D9D", quality1 = "#EADBC0", quality2 = "#4FD13A", quality3 = "#4A9BFF", quality4 = "#C9A0F5",
        quality5 = "#FF9A3D",
        tagCaster = "#8DB4E8", tagPhysical = "#E6907C", tagTank = "#D4AE76", tagEffect = "#8CCB8C", tagFire = "#FF8A5C",
        tagFrost = "#6FC3FF", tagNature = "#86D46E", tagShadow = "#B994F0", tagArcane = "#F08CD8", tagAll = "#E9C46A",
        tagDefault = "#EADBC0", tagDot = "#7C6A52",
        skillOrange = "#FF8040", skillYellow = "#F2D35A", skillGreen = "#5FCF5F", skillGrey = "#9A9A9A",
        standingRed = "#FF6B5B", standingOrange = "#FF9A4A", standingYellow = "#E8C85A", standingGreen = "#5FCF5F",
        reqLevel = "#FF6B5B",
        barLabel = "#C9A24F", barCheck = "#D9C6A3",
        style = { grain = false, shine = true, caps = true, doubleRule = true, numerals = "roman", labelShadow = 0.6,
            boldStamps = true, darkDialogs = true },
    },
    -- Linen: calm, dimmed paper rather than white. Each surface sits a clear step from the next (side panels,
    -- bars, boss bands, rows), and every text colour meets 4.5:1 on the surfaces it is drawn on.
    linen = {
        accent = "#7E2418", border = "#6B5A41", window = "#C3B497", panel = "#C3B497", divider = "#A8987C",
        field = "#F1ECE3", text = "#16110E", secondary = "#3B322A", buttonTop = "#F1ECE3", buttonBottom = "#E0D7C7",
        active = "#E3CFA2", tab = "#D9CFBD", columnHeader = "#6C3836", saved = "#CFE0CB", check = "#2E6B36",
        glow = { "#F1ECE3", 0.85 }, highlight = { "#000000", 0.06 },
        row = "#E8E0D2", rowStripe = "#DED5C5", rowDivider = "#BDAF97", rowHighlight = { "#5A1A12", 0.08 },
        rowText = "#16110E", rowSecondary = "#40362D", rowField = "#F1ECE3", chipBorder = "#A8833A",
        rowRule = { "#BDAF97", 1 }, branch = { "#7E2418", 0.5 }, groupRule = { "#9C7E48", 1 },
        headerRule = { "#9C7E48", 0.7 },
        woodDark = "#2B2622", woodLight = "#2B2622", capDark = "#2B2622", capLight = "#2B2622", paperBar = "#D9CFBD",
        headerBand = "#D8C39A", ink = "#7E2418", inkHeading = "#7E2418", rollerText = "#CFC4B4",
        rollerMuted = "#BDB2A3", rollerLabel = "#EDE5D8", wordmark = "#E3BE5C",
        sidebarTop = "#C3B497", sidebarBottom = "#C3B497", sidebarEdge = "#8C7A5D", sidebarMargin = { "#8C7A5D", 0 },
        sidebarHeading = "#5C140C", sidebarBand = { "#5A4A30", 0.22 }, sidebarRule = { "#7E2418", 0.6 },
        numeral = "#553518", columnText = "#FFF4E6", columnAccent = "#F2D68A", columnRule = "#6C3836",
        columnDivider = { "#FFF4E6", 0.3 },
        stampBisFill = "#8E2A1C", stampBisText = "#FFF4E6", stampGreat = "#7E2418", stampGood = "#4E4235",
        stampOkay = "#584C3F", stampPvp = "#28425C", stampPvpText = "#FFF4E6",
        quality0 = "#505050", quality1 = "#16110E", quality2 = "#165509", quality3 = "#003F87", quality4 = "#521A86",
        quality5 = "#7E3A00",
        tagCaster = "#113C72", tagPhysical = "#7A1D0F", tagTank = "#4C330F", tagEffect = "#1A5222", tagFire = "#852607",
        tagFrost = "#0E4A75", tagNature = "#1F5410", tagShadow = "#42206C", tagArcane = "#6F185C", tagAll = "#5A4106",
        tagDefault = "#16110E", tagDot = "#7A6B57",
        skillOrange = "#723103", skillYellow = "#4F4100", skillGreen = "#134E10", skillGrey = "#4A4440",
        standingRed = "#861812", standingOrange = "#763006", standingYellow = "#544500", standingGreen = "#16520F",
        reqLevel = "#8F1B15",
        barLabel = "#7E2418", barCheck = "#16110E",
        style = { grain = false, shine = false, caps = false, doubleRule = false, numerals = "arabic", labelShadow = 0,
            boldStamps = false, darkDialogs = false, lightPanels = true },
    },
    -- Herbarium: the green one. A muted sage list between dark forest panels, under a forest green header. Text on the
    -- list keeps Linen's 4.5:1 rule.
    herbarium = {
        accent = "#CFE39A", border = "#5B7A4C", window = "#1D3024", panel = "#2A4231", divider = "#4A6650",
        field = "#14231A", text = "#E9F1DC", secondary = "#B2C4A2", buttonTop = "#3D6A42", buttonBottom = "#22422B",
        active = "#3C5A30", tab = "#22382A", columnHeader = "#4A3A24", saved = "#1F5C2E", check = "#86E26C",
        glow = { "#CFE39A", 0.16 }, highlight = { "#FFFFFF", 0.08 },
        row = "#A5B08D", rowStripe = "#99A480", rowDivider = "#7B8862", rowHighlight = { "#1D4420", 0.08 },
        rowText = "#11170E", rowSecondary = "#242C1C", rowField = "#B4BF9F", chipBorder = "#4A6B2C",
        rowRule = { "#7B8862", 1 }, branch = { "#1D4420", 0.5 }, groupRule = { "#3F5D25", 1 },
        headerRule = { "#3F5D25", 0.7 },
        woodDark = "#0F2116", woodLight = "#3A6638", capDark = "#6B3D1C", capLight = "#E8B07A", paperBar = "#8A9671",
        headerBand = "#869A62", ink = "#122F14", inkHeading = "#1D4420", rollerText = "#E4EFD2",
        rollerMuted = "#D3E2BE", rollerLabel = "#F1F7E4", wordmark = "#E3F2B4",
        sidebarTop = "#2C4634", sidebarBottom = "#192B1F", sidebarEdge = "#5B7A4C", sidebarMargin = { "#4A6240", 0 },
        sidebarHeading = "#CFE39A", sidebarBand = { "#0B1610", 0.4 }, sidebarRule = { "#CFE39A", 0.45 },
        numeral = "#C9A66B", columnText = "#F6F1E2", columnAccent = "#D3EC94", columnRule = "#4A3A24",
        columnDivider = { "#F2F6E6", 0.3 },
        stampBisFill = "#8A2B14", stampBisText = "#FBF3E8", stampGreat = "#641D0C", stampGood = "#2B3A23",
        stampOkay = "#303828", stampPvp = "#1B3755", stampPvpText = "#F2F6FA",
        quality0 = "#343631", quality1 = "#11170E", quality2 = "#093F05", quality3 = "#003371", quality4 = "#4C167E",
        quality5 = "#5A2700",
        tagCaster = "#0D3568", tagPhysical = "#6A160D", tagTank = "#47310F", tagEffect = "#0A3D2D", tagFire = "#661C05",
        tagFrost = "#06385B", tagNature = "#133E09", tagShadow = "#42206C", tagArcane = "#611451", tagAll = "#473204",
        tagDefault = "#11170E", tagDot = "#59664A",
        skillOrange = "#5C2602", skillYellow = "#403400", skillGreen = "#0D3F0B", skillGrey = "#343631",
        standingRed = "#6C110C", standingOrange = "#5C2503", standingYellow = "#403500", standingGreen = "#0E3E09",
        reqLevel = "#6C110A",
        barLabel = "#122F14", barCheck = "#11170E",
        sideRed = "#FFC4B6", sideOrange = "#FCCB98", sideYellow = "#EBD571", sideGreen = "#9BE08A",
        style = { grain = false, shine = true, caps = true, doubleRule = true, numerals = "roman", labelShadow = 0.6,
            boldStamps = true, darkDialogs = true },
    },
    -- Moonwell: a night elf glade after dark. Deep violet, silver end caps and moonwater teal.
    moonwell = {
        accent = "#CFE0FA", border = "#5A5C94", window = "#1A1732", panel = "#1A1732", divider = "#3A3763",
        field = "#0F0D22", text = "#E6E8F8", secondary = "#A9AAD0", buttonTop = "#34508A", buttonBottom = "#1F2E5C",
        active = "#2F3A6E", tab = "#231F42", columnHeader = "#1C4653", saved = "#17453F", check = "#6FE3D0",
        glow = { "#7FE3DC", 0.13 }, highlight = { "#FFFFFF", 0.06 },
        row = "#242041", rowStripe = "#2A264B", rowDivider = "#38345F", rowHighlight = { "#7FE3DC", 0.07 },
        rowText = "#E6E8F8", rowSecondary = "#ABABD2", rowField = "#332E5A", chipBorder = "#7FE3DC",
        rowRule = { "#7FE3DC", 0.13 }, branch = { "#7FE3DC", 0.45 }, groupRule = { "#7FE3DC", 0.50 },
        headerRule = { "#7FE3DC", 0.25 },
        woodDark = "#0D0B20", woodLight = "#443F86", capDark = "#4B5478", capLight = "#E4EDFB", paperBar = "#1E1B3A",
        headerBand = "#203A56", ink = "#7FE3DC", inkHeading = "#DDEBFF", rollerText = "#D3D6F2",
        rollerMuted = "#B9BCE0", rollerLabel = "#E6E8F8", wordmark = "#E4EDFB",
        sidebarTop = "#15122C", sidebarBottom = "#0D0B1F", sidebarEdge = "#5A5C94", sidebarMargin = "#5A5C94",
        sidebarHeading = "#CFE0FA", sidebarBand = { "#E6E8F8", 0.1 }, sidebarRule = { "#CFE0FA", 0.45 },
        numeral = "#7FC9D6", columnText = "#E0F4F4", columnAccent = "#9FF0E6", columnRule = "#0D0B20",
        columnDivider = { "#E0F4F4", 0.2 },
        stampBisFill = "#7FE3DC", stampBisText = "#0F1230", stampGreat = "#7FE3DC", stampGood = "#B4B8E0",
        stampOkay = "#9899C2", stampPvp = "#3B5FA8", stampPvpText = "#F0F4FF",
        quality0 = "#A3A3A8", quality1 = "#F0F1FA", quality2 = "#5FE05A", quality3 = "#6CB4FF", quality4 = "#D9A8FF",
        quality5 = "#FFA552",
        tagCaster = "#8FC1FF", tagPhysical = "#FF9C8F", tagTank = "#E2BE8C", tagEffect = "#86DDA6", tagFire = "#FF9A6E",
        tagFrost = "#7FD0FF", tagNature = "#92DE7C", tagShadow = "#C7A6FF", tagArcane = "#F59AE0", tagAll = "#EDD38A",
        tagDefault = "#E6E8F8", tagDot = "#7577A8",
        skillOrange = "#FF9152", skillYellow = "#F2D86A", skillGreen = "#74DB74", skillGrey = "#A6A6AE",
        standingRed = "#FF8578", standingOrange = "#FFA35C", standingYellow = "#EDD06A", standingGreen = "#74DB74",
        reqLevel = "#FF8578",
        barLabel = "#7FC9D6", barCheck = "#CFD2F0",
        style = { grain = false, shine = true, caps = true, doubleRule = true, numerals = "roman", labelShadow = 0.6,
            boldStamps = true, darkDialogs = true },
    },
    -- Scarlet: deep wine red with bone-white accents.
    scarlet = {
        accent = "#F2D6B0", border = "#7A3A46", window = "#1D090F", panel = "#1D090F", divider = "#4A1E2A",
        field = "#120508", text = "#F6E9E4", secondary = "#C9A3A4", buttonTop = "#8E1C34", buttonBottom = "#4F0D1C",
        active = "#5E1526", tab = "#2A0F16", columnHeader = "#12060A", saved = "#1F4230", check = "#74D39A",
        glow = { "#F2D6B0", 0.13 }, highlight = { "#FFFFFF", 0.06 },
        row = "#2C1018", rowStripe = "#34151F", rowDivider = "#4A2029", rowHighlight = { "#F2D6B0", 0.07 },
        rowText = "#F6E9E4", rowSecondary = "#C9A3A4", rowField = "#431C27", chipBorder = "#F2D6B0",
        rowRule = { "#F2D6B0", 0.12 }, branch = { "#F2D6B0", 0.45 }, groupRule = { "#F2D6B0", 0.45 },
        headerRule = { "#F2D6B0", 0.25 },
        woodDark = "#1C050B", woodLight = "#85172E", capDark = "#5E5450", capLight = "#F3EAE0", paperBar = "#240C13",
        headerBand = "#5A1424", ink = "#F2D6B0", inkHeading = "#FBEBD6", rollerText = "#F3DAD6",
        rollerMuted = "#E8C6C3", rollerLabel = "#FBEFEA", wordmark = "#F7E6D0",
        sidebarTop = "#17070C", sidebarBottom = "#0F0407", sidebarEdge = "#7A3A46", sidebarMargin = "#7A3A46",
        sidebarHeading = "#F2D6B0", sidebarBand = { "#F6E9E4", 0.1 }, sidebarRule = { "#F2D6B0", 0.45 },
        numeral = "#D98A90", columnText = "#EAD3CB", columnAccent = "#F2D6B0", columnRule = "#4A1E2A",
        columnDivider = { "#EAD3CB", 0.2 },
        stampBisFill = "#F2DFC6", stampBisText = "#6E0F22", stampGreat = "#F2D6B0", stampGood = "#D0B0AC",
        stampOkay = "#B8928F", stampPvp = "#39598C", stampPvpText = "#F0F4FF",
        quality0 = "#A8A3A3", quality1 = "#F6E9E4", quality2 = "#5AD94A", quality3 = "#6CB4FF", quality4 = "#D3A0FF",
        quality5 = "#FFA24A",
        tagCaster = "#8FC1FF", tagPhysical = "#FF9E90", tagTank = "#E2BE8C", tagEffect = "#86DDA6", tagFire = "#FF9A6E",
        tagFrost = "#7FD0FF", tagNature = "#92DE7C", tagShadow = "#C7A6FF", tagArcane = "#F59AE0", tagAll = "#EDD38A",
        tagDefault = "#F6E9E4", tagDot = "#8F6066",
        skillOrange = "#FF9152", skillYellow = "#F2D86A", skillGreen = "#74DB74", skillGrey = "#A6A6AE",
        standingRed = "#FF8578", standingOrange = "#FFA35C", standingYellow = "#EDD06A", standingGreen = "#74DB74",
        reqLevel = "#FF8578",
        barLabel = "#D98A90", barCheck = "#EAD3CB",
        style = { grain = false, shine = true, caps = true, doubleRule = true, numerals = "roman", labelShadow = 0.6,
            boldStamps = true, darkDialogs = true },
    },
    -- Black Lotus: near-black surfaces lit from above and falling into shadow, thin grey lines and the flower's dusty
    -- pink as the only accent.
    blacklotus = {
        accent = "#EBA0BC", border = "#3C3A40", window = "#0F0E10", panel = "#0B0A0C", divider = "#302E34",
        field = "#09090B", text = "#E9E9EB", secondary = "#A3A2A9", buttonTop = "#2B292F", buttonBottom = "#161518",
        active = "#35212A", tab = "#1B1A1E", columnHeader = "#171619", saved = "#0E2A1B", check = "#4FBF7C",
        glow = { "#EBA0BC", 0.12 }, highlight = { "#FFFFFF", 0.06 },
        row = "#100F11", rowStripe = "#151417", rowDivider = "#070708", rowHighlight = { "#EBA0BC", 0.07 },
        rowText = "#E9E9EB", rowSecondary = "#A3A2A9", rowField = "#1F1E23", chipBorder = "#EBA0BC",
        rowRule = { "#2C2A30", 0.7 }, branch = { "#EBA0BC", 0.45 }, groupRule = { "#EBA0BC", 0.45 },
        headerRule = { "#3C3A40", 1 },
        woodDark = "#09080A", woodLight = "#2B292F", capDark = "#09080A", capLight = "#2B292F", paperBar = "#141316",
        headerBand = "#1B1419", ink = "#EBA0BC", inkHeading = "#F6D3DF", rollerText = "#B4B3BA",
        rollerMuted = "#9C9BA2", rollerLabel = "#DCDCDF", wordmark = "#F0B4CA", rollerEdge = "#3C3A40",
        sidebarTop = "#1E1D20", sidebarBottom = "#09080A", sidebarEdge = "#302E34", sidebarMargin = { "#2A2A2D", 0 },
        sidebarHeading = "#EBA0BC", sidebarBand = { "#E9E9EB", 0.1 }, sidebarRule = { "#EBA0BC", 0.45 },
        numeral = "#97969D", columnText = "#A9A9AF", columnAccent = "#EBA0BC", columnRule = "#070708",
        columnDivider = { "#A9A9AF", 0.2 },
        stampBisFill = "#EBA0BC", stampBisText = "#14070C", stampGreat = "#EBA0BC", stampGood = "#A9A9AF",
        stampOkay = "#929199", stampPvp = "#7FAEE6", stampPvpText = "#05080C",
        quality0 = "#9D9D9D", quality1 = "#E9E9EB", quality2 = "#46D034", quality3 = "#4A9BFF", quality4 = "#BC84F8",
        quality5 = "#FF9A3D",
        tagCaster = "#7FAEE6", tagPhysical = "#E5917F", tagTank = "#CDA874", tagEffect = "#7CC48A", tagFire = "#FF8A5C",
        tagFrost = "#6FC3FF", tagNature = "#7CD46A", tagShadow = "#B58CF0", tagArcane = "#F08CD8", tagAll = "#E2C16B",
        tagDefault = "#E9E9EB", tagDot = "#56565B",
        skillOrange = "#FF8040", skillYellow = "#F2D35A", skillGreen = "#5FCF5F", skillGrey = "#9A9A9A",
        standingRed = "#FF6B5B", standingOrange = "#FF9A4A", standingYellow = "#E8C85A", standingGreen = "#5FCF5F",
        reqLevel = "#FF6B5B",
        barLabel = "#9C9BA2", barCheck = "#C6C6CA",
        -- Shaded from top to bottom (see theme.Surface).
        rowTop = "#1B1A1D", rowStripeTop = "#212023", headerBandTop = "#33232B", columnHeaderTop = "#2D2B30",
        woodDarkTop = "#2E2C31", windowTop = "#1E1D20",
        style = { grain = false, shine = false, caps = false, doubleRule = false, numerals = "arabic", labelShadow = 0,
            boldStamps = false, darkDialogs = true, shadows = true },
    },
}
-- The order and names Settings shows: the light themes first, then the dark ones.
theme.themes = {
    { key = "ledger", label = "Ledger" },
    { key = "linen", label = "Linen" },
    { key = "herbarium", label = "Herbarium" },
    { key = "midnight", label = "Midnight Ledger" },
    { key = "slate", label = "Slate" },
    { key = "moonwell", label = "Moonwell" },
    { key = "scarlet", label = "Scarlet" },
    { key = "blacklotus", label = "Black Lotus" },
}

-- What a character that has never picked a theme gets.
theme.DEFAULT = "midnight"

-- Colour tables are made once and filled in place, so anything that kept one sees the theme's value.
theme.colors = {}
local colors = theme.colors
local function Fill(target, value)
    local hex, alpha = value, 1
    if type(value) == "table" then hex, alpha = value[1], value[2] end
    local r, g, b = hex:match("^#?(%x%x)(%x%x)(%x%x)$")
    target[1], target[2], target[3], target[4] = tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255, alpha
    return target
end

-- One colour of any theme, not just the one on screen (the first-time setup draws every theme).
function theme.PaletteColor(key, name)
    return Fill({}, PALETTES[key] and PALETTES[key][name] or PALETTES.ledger[name])
end

-- Colours only some themes have: a hairline round flat rollers, the upper shade of a surface that darkens downwards
-- (theme.Surface), and standing names for side panels that are dark beside light rows.
local OPTIONAL_COLORS = {
    "rollerEdge", "rowTop", "rowStripeTop", "headerBandTop", "columnHeaderTop", "woodDarkTop", "windowTop",
    "sideRed", "sideOrange", "sideYellow", "sideGreen",
}

theme.key = "ledger"
theme.style = {}
function theme.SetPalette(key)
    if not PALETTES[key] then key = "ledger" end
    theme.key = key
    -- Missing names fall back to Ledger's, so a theme only ever adds looks, never holes.
    for name, value in pairs(PALETTES.ledger) do
        if name ~= "style" then
            colors[name] = Fill(colors[name] or {}, PALETTES[key][name] or value)
        end
    end
    colors.stampBisLine = Fill(colors.stampBisLine or {}, PALETTES[key].stampBisLine or PALETTES[key].stampBisFill
        or PALETTES.ledger.stampBisFill)
    for name, value in pairs(PALETTES[key].style) do theme.style[name] = value end
    for _, name in ipairs(OPTIONAL_COLORS) do
        colors[name] = PALETTES[key][name] and Fill(colors[name] or {}, PALETTES[key][name]) or nil
    end
    if theme.OnPaletteChanged then theme.OnPaletteChanged() end
end
theme.SetPalette("ledger")

-- Item names on rows use the theme's quality tones, which stay readable on its rows. Dialogs pass onDark, and
-- get the game's own quality colours where the theme's dialogs are dark.
local rowNameColors = {
    [0] = colors.quality0, [1] = colors.quality1, [2] = colors.quality2, [3] = colors.quality3,
    [4] = colors.quality4, [5] = colors.quality5,
}

function theme.QualityTextColor(quality, onDark)
    if onDark and not theme.style.darkDialogs then onDark = false end
    local color = not onDark and rowNameColors[quality]
    if color then return color[1], color[2], color[3] end
    local blizzard = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if blizzard then return blizzard.r, blizzard.g, blizzard.b end
    local fallback = onDark and colors.text or colors.rowText
    return fallback[1], fallback[2], fallback[3]
end

function theme.QualityBorderColor(quality)
    local blizzard = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if blizzard then return blizzard.r, blizzard.g, blizzard.b end
    return colors.divider[1], colors.divider[2], colors.divider[3]
end

-- Class names on a light theme's panels: the game's class colours (Priest white, Rogue yellow) don't read on
-- paper, so each class gets a deep tone of its own hue that meets 4.5:1 on the side panels and rows.
local PANEL_CLASS_COLORS = {
    WARRIOR = "#5A3C1E", PALADIN = "#73244D", HUNTER = "#2D4C0F", ROGUE = "#4C4300", PRIEST = "#3E3E3E",
    SHAMAN = "#003D82", MAGE = "#05485C", WARLOCK = "#383A8E", DRUID = "#703000",
}
for token, hex in pairs(PANEL_CLASS_COLORS) do PANEL_CLASS_COLORS[token] = Fill({}, hex) end

-- onDark: the colour sits on something dark whatever the theme (the game's own dropdowns, menus and tooltips).
function theme.ClassColor(classToken, onDark)
    if theme.style.lightPanels and not onDark and PANEL_CLASS_COLORS[classToken or ""] then
        local color = PANEL_CLASS_COLORS[classToken]
        return color[1], color[2], color[3]
    end
    local color = classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
    if color then return color.r, color.g, color.b end
    return colors.text[1], colors.text[2], colors.text[3]
end

-- Every label uses one face at a few sizes: the client's standard font (Friz Quadrata, or the locale's own) unless
-- Settings picks one of the light fonts Lootique ships. The "+" glyph and the wordmark always keep their own.
local standardFont = STANDARD_TEXT_FONT or (GameFontNormal and GameFontNormal:GetFont()) or "Fonts\\FRIZQT__.TTF"
-- The sizes at 100% Text size (Settings scales them from 80% to 120%, see theme.SetTextScale).
local fontSizes = {
    Heading = 14, Tab = 12, Item = 12, Body = 12, Small = 11, Stamp = 11, Plus = 18,
}
-- Fonts to pick from. scale evens out letter sizes, so each face takes about the room the game font does.
-- latinOnly: no Cyrillic letters, so Russian clients keep the game font. Korean and Chinese clients always do (none
-- of these has their letters).
local FONT_FOLDER = "Interface\\AddOns\\Lootique\\Media\\Fonts\\"
theme.fontChoices = {
    { key = "game", label = "Game font" },
    { key = "noto", label = "Noto Sans", file = FONT_FOLDER .. "NotoSans-Regular.ttf" },
    { key = "atkinson", label = "Atkinson Hyperlegible", file = FONT_FOLDER .. "AtkinsonHyperlegible-Regular.ttf",
        latinOnly = true },
    { key = "alegreya", label = "Alegreya", file = FONT_FOLDER .. "Alegreya-Regular.ttf", scale = 1.08 },
    -- The game's own narrow chat font, so nothing to download.
    { key = "narrow", label = "Arial Narrow", file = "Fonts\\ARIALN.TTF" },
}
local fontByKey = {}
for _, choice in ipairs(theme.fontChoices) do fontByKey[choice.key] = choice end
local GAME_FONT_ONLY = { koKR = true, zhCN = true, zhTW = true }

-- Whether a font can show this client's language.
function theme.FontAvailable(key)
    local choice = fontByKey[key]
    if not choice then return false end
    if not choice.file then return true end
    local locale = GetLocale and GetLocale() or "enUS"
    if GAME_FONT_ONLY[locale] then return false end
    return not (choice.latinOnly and locale == "ruRU")
end

theme.fontFace = "game"
theme.fonts = {}
-- Tabs and tickboxes sized to their text, fitted again when the Text size or font changes.
theme.fitted = setmetatable({}, { __mode = "k" })
local function ApplyFonts()
    local choice = theme.FontAvailable(theme.fontFace) and fontByKey[theme.fontFace] or fontByKey.game
    local scale = theme.textScale or 1
    for name, size in pairs(fontSizes) do
        local font = theme.fonts[name]
        if name == "Plus" then
            font:SetFont(standardFont, size, "")
        else
            local height = math.floor(size * scale * (choice.scale or 1) + 0.5)
            -- The standard font goes on first, so a file that fails to load leaves readable text. Classic Era's
            -- SetFont returns nothing, so a missing font can't be detected.
            font:SetFont(standardFont, height, "")
            if choice.file then font:SetFont(choice.file, height, "") end
        end
    end
end
for name in pairs(fontSizes) do
    local font = CreateFont("LootiqueFont" .. name)
    theme.fonts[name] = font
end

-- The one exception: the "Lootique" wordmark uses Morpheus, the client's own storybook font. The standard
-- font goes on first, so a client without Morpheus keeps it. Classic Era's SetFont returns nothing, so its
-- result can't be used to detect a missing font.
local wordmark = CreateFont("LootiqueFontWordmark")
wordmark:SetFont(standardFont, 22, "")
wordmark:SetFont("Fonts\\MORPHEUS.TTF", 32, "")
theme.fonts.Wordmark = wordmark

-- Settings "Font": the face for every Lootique label (sizes stay as they are). Unknown or unsupported keys use
-- the game font.
function theme.SetFontFace(key)
    theme.fontFace = fontByKey[key] and key or "game"
    ApplyFonts()
    theme.stampLaneDirty = true
end

-- Blizzard's own art, shipped with every Classic Era client since 1.0, so Lootique adds no image files.
theme.textures = {
    paper = "Interface\\Stationery\\StationeryTest1", -- the parchment of an opened letter
}

function theme.SetColor(target, color, alpha)
    target:SetColorTexture(color[1], color[2], color[3], alpha or color[4] or 1)
end

function theme.SetTextColor(label, color)
    label:SetTextColor(color[1], color[2], color[3], color[4] or 1)
end

-- Vertical gradient with a flat fallback for clients without the ColorMixin form of SetGradient.
function theme.SetGradient(texture, top, bottom)
    texture:SetColorTexture(1, 1, 1, 1)
    local ok = CreateColor and pcall(texture.SetGradient, texture, "VERTICAL",
        CreateColor(bottom[1], bottom[2], bottom[3], 1), CreateColor(top[1], top[2], top[3], 1))
    if not ok then
        texture:SetColorTexture((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2, (top[3] + bottom[3]) / 2, 1)
    end
end

function theme.Fill(frame, color, layer, sublevel)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
    texture:SetAllPoints()
    theme.SetColor(texture, color)
    return texture
end

-- A surface in one of the theme's colours, by name. A theme with a "<name>Top" colour shades it from that at the top
-- down to the colour itself; the others get a flat fill.
function theme.Surface(frame, name, layer, sublevel)
    local texture = theme.Fill(frame, colors[name], layer, sublevel)
    if colors[name .. "Top"] then theme.SetGradient(texture, colors[name .. "Top"], colors[name]) end
    return texture
end

-- A soft shadow along one inside edge of a frame, in themes with style.shadows. One still texture, so it costs nothing
-- per frame. Clients without the ColorMixin form of SetGradient go without.
function theme.Shadow(frame, edge, size, alpha, layer, sublevel)
    if not theme.style.shadows or not CreateColor then return nil end
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 2)
    texture:SetColorTexture(1, 1, 1, 1)
    local dark, clear = CreateColor(0, 0, 0, alpha), CreateColor(0, 0, 0, 0)
    -- SetGradient's colours run bottom to top, and left to right.
    local first, second = clear, dark
    if edge == "BOTTOM" or edge == "LEFT" then first, second = dark, clear end
    if edge == "TOP" or edge == "BOTTOM" then
        texture:SetPoint(edge .. "LEFT")
        texture:SetPoint(edge .. "RIGHT")
        texture:SetHeight(size)
    else
        texture:SetPoint("TOP" .. edge)
        texture:SetPoint("BOTTOM" .. edge)
        texture:SetWidth(size)
    end
    if not pcall(texture.SetGradient, texture, (edge == "TOP" or edge == "BOTTOM") and "VERTICAL" or "HORIZONTAL",
        first, second) then
        texture:Hide()
    end
    return texture
end

-- Parchment grain laid over a flat fill. Low alpha keeps the palette and adds the feel of paper or leather.
function theme.Grain(frame, alpha, layer, sublevel)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
    texture:SetAllPoints()
    -- Themes without grain still get a texture (callers show and hide it), but an empty, see-through one.
    if not theme.style.grain then
        texture:SetAlpha(0)
        return texture
    end
    texture:SetTexture(theme.textures.paper)
    -- The letter's middle, away from its torn edges.
    texture:SetTexCoord(0.08, 0.92, 0.12, 0.88)
    texture:SetAlpha(alpha)
    return texture
end

-- A scroll's wooden roller: a shaded cylinder (two gradients meeting at a highlight) with gold end caps.
-- Built once from colour textures, so it costs nothing per frame.
function theme.Roller(frame)
    local function Cylinder(owner, dark, light, layer, sublevel)
        local upper = owner:CreateTexture(nil, layer, nil, sublevel)
        upper:SetPoint("TOPLEFT")
        upper:SetPoint("TOPRIGHT")
        upper:SetPoint("BOTTOM", owner, "CENTER", 0, 2)
        theme.SetGradient(upper, dark, light)
        local lower = owner:CreateTexture(nil, layer, nil, sublevel)
        lower:SetPoint("TOPLEFT", upper, "BOTTOMLEFT")
        lower:SetPoint("BOTTOMRIGHT")
        theme.SetGradient(lower, light, dark)
    end
    if theme.style.shine then
        Cylinder(frame, colors.woodDark, colors.woodLight, "BACKGROUND", -3)
    else
        -- Flat themes: one plain bar, with a hairline along its edges where the theme has one.
        theme.Surface(frame, "woodDark", "BACKGROUND", -3)
        if colors.rollerEdge then
            for _, edge in ipairs({ "TOP", "BOTTOM" }) do
                local line = frame:CreateTexture(nil, "BACKGROUND", nil, -1)
                line:SetHeight(1)
                line:SetPoint(edge .. "LEFT")
                line:SetPoint(edge .. "RIGHT")
                theme.SetColor(line, colors.rollerEdge)
            end
        end
    end
    theme.Grain(frame, 0.06, "BACKGROUND", -2)
    if not theme.style.caps then return end
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local cap = CreateFrame("Frame", nil, frame)
        cap:SetWidth(8)
        cap:SetPoint("TOP", 0, -3)
        cap:SetPoint("BOTTOM", 0, 3)
        cap:SetPoint(side, 0, 0)
        Cylinder(cap, colors.capDark, colors.capLight, "ARTWORK", 0)
    end
end

-- A ruled double line, as under a ledger's headings.
function theme.DoubleRule(parent, color, alpha, layer)
    local lines = {}
    -- Flat themes draw a single rule.
    for index = 1, theme.style.doubleRule and 2 or 1 do
        local line = parent:CreateTexture(nil, layer or "ARTWORK")
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", 0, (index - 1) * 3)
        line:SetPoint("BOTTOMRIGHT", 0, (index - 1) * 3)
        theme.SetColor(line, color, alpha)
        lines[index] = line
    end
    return lines
end

-- BiS rank badges look like ink stamps: BiS filled, the others outlined and lighter by rank. Every guide's
-- picks share these four words (see BisGuides.lua), plus BiS-PvP for the best PvP gear. The client has no bold font, so the label is drawn
-- twice: its shadow, in the same colour and one pixel to the right, thickens every stroke. The frame is
-- two pixels wide to match.
local STAMP = { height = 18, padding = 12, line = 2 }
local stampStyles = {
    BiS = { fill = colors.stampBisFill, line = colors.stampBisLine, text = colors.stampBisText },
    Great = { line = colors.stampGreat, text = colors.stampGreat },
    Good = { line = colors.stampGood, text = colors.stampGood },
    Okay = { line = colors.stampOkay, text = colors.stampOkay },
    -- The best PvP gear a guide doesn't rank: filled like BiS, in the theme's blue ink.
    ["BiS-PvP"] = { fill = colors.stampPvp, line = colors.stampPvp, text = colors.stampPvpText },
}
function theme.CreateStamp(parent)
    local stamp = CreateFrame("Frame", nil, parent)
    stamp:SetHeight(STAMP.height)
    stamp.fill = theme.Fill(stamp, colors.ink)
    -- Flat themes use a thin, unbolded stamp.
    stamp.border = theme.Border(stamp, colors.ink, theme.style.boldStamps and STAMP.line or 1)
    stamp.label = stamp:CreateFontString(nil, "OVERLAY")
    stamp.label:SetFontObject(theme.fonts.Stamp)
    -- Half a pixel left of centre, so the label and its shadow together sit in the middle.
    stamp.label:SetPoint("CENTER", -0.5, 0)
    stamp.label:SetShadowOffset(1, 0)
    function stamp:SetTag(tag)
        local style = stampStyles[tag] or stampStyles.Okay
        self.fill:SetShown(style.fill ~= nil)
        if style.fill then theme.SetColor(self.fill, style.fill) end
        self.border:SetColor(style.line)
        theme.SetTextColor(self.label, style.text)
        self.label:SetShadowColor(style.text[1], style.text[2], style.text[3], theme.style.boldStamps and 1 or 0)
        self.label:SetText(tag)
        self:SetWidth(math.ceil(self.label:GetStringWidth()) + 1 + STAMP.padding)
    end
    return stamp
end

-- The Notes column keeps a lane as wide as the widest stamp, so every note starts at the same place.
local stampLane
function theme.StampLaneWidth()
    if theme.stampLaneDirty then stampLane, theme.stampLaneDirty = nil, nil end
    if not stampLane then
        local widest = 0
        for tag in pairs(stampStyles) do
            widest = math.max(widest, theme.MeasureText(theme.fonts.Stamp, tag) + 1 + STAMP.padding)
        end
        stampLane = math.max(widest, 30) + 4
    end
    return stampLane
end

-- I, II, III... for any count: Blackrock Depths has more than twenty bosses.
function theme.RomanNumeral(number)
    local text = ""
    for _, step in ipairs({ { 50, "L" }, { 40, "XL" }, { 10, "X" }, { 9, "IX" }, { 5, "V" }, { 4, "IV" }, { 1, "I" } }) do
        while number >= step[1] do
            text, number = text .. step[2], number - step[1]
        end
    end
    return text
end

-- Boss numbers: Roman in the ledger themes, plain numbers in the flat ones.
function theme.ChapterNumber(number)
    if theme.style.numerals == "arabic" then return tostring(number) end
    return theme.RomanNumeral(number)
end

-- The width of a text in a font, from one hidden font string.
local measure
function theme.MeasureText(font, text)
    if not measure then
        measure = UIParent:CreateFontString(nil, "OVERLAY")
        measure:Hide()
    end
    measure:SetFontObject(font)
    measure:SetText(text)
    return math.ceil(measure:GetStringWidth() or 0)
end

-- "|cffRRGGBB" for a palette colour, to tint part of a text.
function theme.ColorCode(color)
    return ("|cff%02x%02x%02x"):format(math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
        math.floor(color[3] * 255 + 0.5))
end

-- Square-cornered border from four edge textures, so no 9-slice art is needed.
function theme.Border(frame, color, size, layer)
    size = size or 1
    local edges = {}
    local function Edge(a, b, horizontal)
        local edge = frame:CreateTexture(nil, layer or "BORDER")
        edge:SetPoint(a)
        edge:SetPoint(b)
        if horizontal then edge:SetHeight(size) else edge:SetWidth(size) end
        theme.SetColor(edge, color)
        edges[#edges + 1] = edge
    end
    Edge("TOPLEFT", "TOPRIGHT", true)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
    Edge("TOPLEFT", "BOTTOMLEFT", false)
    Edge("TOPRIGHT", "BOTTOMRIGHT", false)
    function edges:SetColor(newColor)
        for _, edge in ipairs(self) do theme.SetColor(edge, newColor) end
    end
    function edges:SetShown(shown)
        for _, edge in ipairs(self) do edge:SetShown(shown) end
    end
    return edges
end

function theme.Label(parent, font, color, layer)
    local label = parent:CreateFontString(nil, layer or "OVERLAY")
    label:SetFontObject(theme.fonts[font or "Body"])
    theme.SetTextColor(label, color or colors.text)
    label:SetShadowColor(0, 0, 0, theme.style.labelShadow or 0.6)
    label:SetShadowOffset(1, -1)
    return label
end

-- Dark ink on parchment, without the drop shadow light text uses.
function theme.RowLabel(parent, font, color, layer)
    local label = theme.Label(parent, font, color or colors.rowText, layer)
    label:SetShadowColor(0, 0, 0, 0)
    return label
end

function theme.Divider(parent, layer)
    local line = parent:CreateTexture(nil, layer or "ARTWORK")
    theme.SetColor(line, colors.divider)
    return line
end

-- The client's standard red button.
function theme.CreateButton(parent, text, width, height)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, height or 24)
    button:SetText(text)
    return button
end

-- Tabs come in three looks. "boxed" (default): dark with light text, red with gold text when active.
-- "roller": on the wooden header, outlined, turning into a parchment tag when active.
-- "ink": on parchment bars, plain ink words with a red-ink underline when active.
function theme.CreateTab(parent, text, font, onClick, style)
    style = style or "boxed"
    local tab = CreateFrame("Button", nil, parent)
    tab.fill = theme.Fill(tab, colors.tab)
    tab.border = theme.Border(tab, colors.divider)
    local label = theme.Label(tab, font or "Tab", colors.text)
    label:SetPoint("CENTER", 0, 0)
    tab:SetFontString(label)
    tab:SetText(text)
    local highlight = tab:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    theme.SetColor(highlight, style == "ink" and colors.rowHighlight or colors.highlight)
    if style == "roller" and not theme.style.shine then highlight:SetColorTexture(1, 1, 1, 0.06) end
    -- Flat themes have no wooden roller, so header tabs there read like the ink tabs: words with an underline.
    local flatRoller = style == "roller" and not theme.style.shine
    if style == "ink" or flatRoller then
        tab.fill:Hide()
        tab.border:SetShown(false)
        label:SetShadowColor(0, 0, 0, 0)
        tab.underline = tab:CreateTexture(nil, "ARTWORK")
        tab.underline:SetHeight(2)
        tab.underline:SetPoint("BOTTOMLEFT", 4, 0)
        tab.underline:SetPoint("BOTTOMRIGHT", -4, 0)
        theme.SetColor(tab.underline, flatRoller and colors.wordmark or colors.ink)
    end
    tab:SetScript("OnClick", onClick)
    function tab:Fit(padding)
        self.fitPadding = padding or 24
        self:SetSize(label:GetStringWidth() + self.fitPadding, 26)
    end
    -- After a Text size change: as wide as the text again, keeping the height a caller may have set.
    function tab:Refit()
        self:SetWidth(label:GetStringWidth() + (self.fitPadding or 24))
    end
    theme.fitted[tab] = true
    function tab:SetActive(active)
        self.active = active
        if style == "ink" then
            self.underline:SetShown(active == true)
            theme.SetTextColor(label, active and colors.rowText or colors.rowSecondary)
        elseif flatRoller then
            self.underline:SetShown(active == true)
            theme.SetTextColor(label, active and colors.rollerLabel or colors.rollerText)
        elseif style == "roller" then
            self.fill:SetShown(active == true)
            theme.SetColor(self.fill, colors.row)
            self.border:SetColor(active and colors.chipBorder or { colors.rollerText[1], colors.rollerText[2], colors.rollerText[3], 0.35 })
            theme.SetTextColor(label, active and colors.rowText or colors.rollerText)
            label:SetShadowColor(0, 0, 0, active and 0 or 0.6)
        else
            theme.SetColor(self.fill, active and colors.active or colors.tab)
            self.border:SetColor(active and colors.accent or colors.divider)
            theme.SetTextColor(label, active and colors.accent or colors.text)
        end
    end
    tab:Fit()
    tab:SetActive(false)
    return tab
end

-- Two or three joined buttons. The active one is red with gold text.
function theme.CreateSegmented(parent, options, width, onSelect)
    local group = CreateFrame("Frame", nil, parent)
    group.buttons = {}
    for _, option in ipairs(options) do
        local button = CreateFrame("Button", nil, group)
        button.fill = theme.Fill(button, colors.field)
        theme.Border(button, colors.divider)
        local label = theme.Label(button, "Body", colors.secondary)
        label:SetAllPoints()
        button:SetFontString(label)
        button:SetText(option.label)
        button:SetScript("OnClick", function() onSelect(option.key) end)
        local highlight = button:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        theme.SetColor(highlight, colors.highlight)
        button.key = option.key
        group.buttons[#group.buttons + 1] = button
    end
    -- Each segment is at least the given width, wider when a bigger text size or font needs it.
    function group:Refit()
        local x = 0
        for _, button in ipairs(self.buttons) do
            local fit = math.max(width, math.ceil(button:GetFontString():GetStringWidth() or 0) + 12)
            button:SetSize(fit, 24)
            button:ClearAllPoints()
            button:SetPoint("LEFT", x, 0)
            x = x + fit
        end
        self:SetSize(x, 24)
    end
    group:Refit()
    theme.fitted[group] = true
    function group:SetSelected(key)
        self.selected = key
        for _, button in ipairs(self.buttons) do
            local active = button.key == key
            theme.SetColor(button.fill, active and colors.active or colors.field)
            theme.SetTextColor(button:GetFontString(), active and colors.accent or colors.secondary)
        end
    end
    return group
end

-- The client's standard checkbox, plus a label.
function theme.CreateCheck(parent, text, onClick)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    local label = theme.Label(check, "Body", colors.text)
    label:SetPoint("LEFT", check, "RIGHT", 2, 0)
    label:SetText(text)
    check.label = label
    function check:Refit() self:SetHitRectInsets(0, -label:GetStringWidth() - 4, 0, 0) end
    check:Refit()
    theme.fitted[check] = true
    check:SetScript("OnClick", function(self) onClick(self:GetChecked()) end)
    return check
end

-- A short hover tip for a control: a title and one plain line of help, the same look as Lootique's other tips.
-- title and text may be functions of the frame, for words that change. Hooked, so the frame's own OnEnter and
-- OnLeave keep working. anchor: a GameTooltip anchor, "ANCHOR_RIGHT" if left out.
local function ShowTip(self)
    local tip = self.lootiqueTip
    local title = tip.title
    if type(title) == "function" then title = title(self) end
    if not title or title == "" then return end
    local text = tip.text
    if type(text) == "function" then text = text(self) end
    GameTooltip:SetOwner(self, tip.anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    if text and text ~= "" then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
end
local function HideTip(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
end
function theme.SetTip(frame, title, text, anchor)
    if not frame then return end
    local hooked = frame.lootiqueTip ~= nil
    frame.lootiqueTip = { title = title, text = text, anchor = anchor }
    if hooked then return end
    frame:HookScript("OnEnter", ShowTip)
    frame:HookScript("OnLeave", HideTip)
    frame:HookScript("OnHide", HideTip)
end

-- Stat tags are tinted by family so a row scans at a glance, in tones that read on the theme's rows.
theme.tagColors = {}
local function TagColors()
    local tagColors = theme.tagColors
    local code = theme.ColorCode
    local caster, physical, tank = code(colors.tagCaster), code(colors.tagPhysical), code(colors.tagTank)
    tagColors.default, tagColors.dot = code(colors.tagDefault), code(colors.tagDot)
    for _, tag in ipairs({ "INT", "SPI", "SPH", "SPC", "SPW", "HEA", "MP5", "PEN" }) do tagColors[tag] = caster end
    for _, tag in ipairs({ "STR", "AGI", "HIT", "CRIT", "ATP", "WPS", "DPS" }) do tagColors[tag] = physical end
    for _, tag in ipairs({ "STA", "DEF", "DDG", "PRY", "BLK", "BKV", "ARM" }) do tagColors[tag] = tank end
    tagColors.PROC, tagColors.USE, tagColors.EQP = code(colors.tagEffect), code(colors.tagEffect), code(colors.tagEffect)
    -- Resistances take their element's colour.
    tagColors.FIR, tagColors.FRO, tagColors.NAT = code(colors.tagFire), code(colors.tagFrost), code(colors.tagNature)
    tagColors.SHA, tagColors.ARC, tagColors.ALL = code(colors.tagShadow), code(colors.tagArcane), code(colors.tagAll)
end

-- Everything that holds a theme colour outside the colour tables follows a theme change here.
function theme.OnPaletteChanged()
    TagColors()
    for name, font in pairs(theme.fonts) do
        local color = name == "Wordmark" and colors.wordmark or colors.text
        font:SetTextColor(color[1], color[2], color[3])
    end
end
theme.OnPaletteChanged()
ApplyFonts()

-- Dialog with a bronze border, gold title and close button.
function theme.CreateDialog(parent, title, width, height)
    local dialog = CreateFrame("Frame", nil, parent)
    dialog:Hide()
    dialog:SetSize(width, height)
    dialog:SetPoint("CENTER")
    dialog:SetFrameStrata("DIALOG")
    dialog:SetFrameLevel(parent:GetFrameLevel() + 20)
    dialog:EnableMouse(true)
    theme.Surface(dialog, "window")
    theme.Border(dialog, colors.border, 2)
    dialog.title = theme.Label(dialog, "Heading", colors.accent)
    dialog.title:SetPoint("TOPLEFT", 16, -12)
    dialog.title:SetText(title)
    local close = CreateFrame("Button", nil, dialog, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetScript("OnClick", function() dialog:Hide() end)
    dialog.close = close
    return dialog
end

-- Input field with a bronze border, built on the stock edit box.
function theme.CreateInput(parent, width, maxLetters)
    local input = CreateFrame("EditBox", nil, parent)
    input:SetSize(width, 26)
    input:SetAutoFocus(false)
    input:SetMaxLetters(maxLetters or 80)
    input:SetFontObject(theme.fonts.Body)
    input:SetTextInsets(8, 8, 0, 0)
    theme.Fill(input, colors.field)
    theme.Border(input, colors.border)
    input:SetScript("OnEscapePressed", input.ClearFocus)
    return input
end

-- Settings "Text size": every Lootique font above scaled together (the "+" glyph and the wordmark stay as they
-- are). Whole point sizes keep the text crisp. Widths measured from text are measured again by theme.RefitText.
theme.textScale = 1
function theme.SetTextScale(scale)
    theme.textScale = scale
    ApplyFonts()
    stampLane = nil
end

function theme.RefitText()
    stampLane = nil
    for widget in pairs(theme.fitted) do widget:Refit() end
end
