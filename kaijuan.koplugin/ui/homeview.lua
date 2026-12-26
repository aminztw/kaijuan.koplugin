-- 開卷全螢幕主畫面：單一清爽入口，整合「找書」、「逛書架」、「我的書庫」三分頁
local Settings = require("settings.settings")
local Sources = require("api.sources")
local Libraries = require("api.libraries")
local GuideView = require("ui.guideview")
local SearchDialog = require("ui.searchdialog")
local BrowserView = require("ui.browserview")
local LibraryDialog = require("ui.librarydialog")
local SettingsDialog = require("ui.settingsdialog")
local UIKit = require("ui.uikit")

local HomeView = {}

local function countEnabledSources()
    local all_ids = Sources.allIds()
    local enabled = Settings:getEnabledSources()
    local valid_set = {}
    for __, sid in ipairs(all_ids) do
        valid_set[sid] = true
    end
    local count = 0
    local seen = {}
    for __, sid in ipairs(enabled) do
        if valid_set[sid] and not seen[sid] then
            seen[sid] = true
            count = count + 1
        end
    end
    return count, #all_ids
end

local function collectBrowsableSources()
    local out = {}
    for __, sid in ipairs(Sources.allIds()) do
        local src = Sources.get(sid)
        if src and src.CAN_BROWSE then
            table.insert(out, { id = sid, source = src })
        end
    end
    return out
end

local function buildShelfCard(deps, width, entry, show_parent, on_open)
    local sc = deps.sc
    local pad_h = sc(12)
    local pad_v = sc(8)
    local inner_w = width - (pad_h * 2) - sc(2)
    local gap = sc(10)
    local btn_w = math.max(sc(104), math.floor(inner_w * 0.26))
    local left_w = math.max(sc(140), inner_w - btn_w - gap)

    local info = UIKit.getSourceInfo(entry.id, entry.source)
    local left_col = deps.VerticalGroup:new {
        align = "left",
        deps.TextWidget:new {
            text = info.display_name,
            face = deps.getFace(20, true),
            bold = true,
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = left_w,
        },
        deps.VerticalSpan:new { width = sc(2) },
        deps.TextWidget:new {
            text = info.badge,
            face = deps.getFace(16, true),
            bold = true,
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = left_w,
        },
        deps.VerticalSpan:new { width = sc(2) },
        deps.TextBoxWidget:new {
            text = info.summary,
            face = deps.getFace(16, false),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            width = left_w,
            alignment = "left",
        },
    }

    local action_btn = UIKit.createButton(deps, {
        text = "前往逛逛",
        width = btn_w,
        height = sc(44),
        text_font_size = 18,
        min_font_size = 14,
        primary = true,
        show_parent = show_parent,
        callback = on_open,
    })

    local row = deps.HorizontalGroup:new {
        align = "center",
        deps.LeftContainer:new {
            dimen = deps.Geom:new { w = left_w, h = left_col:getSize().h },
            left_col,
        },
        deps.HorizontalSpan:new { width = gap },
        deps.RightContainer:new {
            dimen = deps.Geom:new { w = btn_w, h = action_btn:getSize().h },
            action_btn,
        },
    }

    return UIKit.createTappableCard(deps, {
        width = width,
        child = row,
        action_btn = action_btn,
        on_tap = on_open,
        frame_opts = {
            padding_left = pad_h,
            padding_right = pad_h,
            padding_top = pad_v,
            padding_bottom = pad_v,
        },
    })
end

local function buildLibraryCard(deps, width, lib, show_parent, on_browse, on_manage)
    local sc = deps.sc
    local pad_h = sc(12)
    local pad_v = sc(8)
    local inner_w = width - (pad_h * 2) - sc(2)
    local gap = sc(10)
    local btn_w = math.max(sc(96), math.floor(inner_w * 0.24))
    local left_w = math.max(sc(140), inner_w - btn_w - gap)

    local sid = Libraries.sourceId(lib)
    local src = Sources.get(sid)
    local info = UIKit.getSourceInfo(sid, src)

    local left_col = deps.VerticalGroup:new {
        align = "left",
        deps.TextWidget:new {
            text = lib.name or lib.url,
            face = deps.getFace(20, true),
            bold = true,
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = left_w,
        },
        deps.VerticalSpan:new { width = sc(2) },
        deps.TextWidget:new {
            text = info.badge,
            face = deps.getFace(16, true),
            bold = true,
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = left_w,
        },
        deps.VerticalSpan:new { width = sc(2) },
        deps.TextWidget:new {
            text = UIKit.shortenPath(lib.url or "", 34),
            face = deps.getFace(15, false),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = left_w,
        },
    }

    local action_btn = UIKit.createButton(deps, {
        text = "逛書庫",
        width = btn_w,
        height = sc(44),
        text_font_size = 18,
        min_font_size = 15,
        primary = true,
        show_parent = show_parent,
        callback = on_browse,
    })

    local row = deps.HorizontalGroup:new {
        align = "center",
        deps.LeftContainer:new {
            dimen = deps.Geom:new { w = left_w, h = left_col:getSize().h },
            left_col,
        },
        deps.HorizontalSpan:new { width = gap },
        deps.RightContainer:new {
            dimen = deps.Geom:new { w = btn_w, h = action_btn:getSize().h },
            action_btn,
        },
    }

    return UIKit.createTappableCard(deps, {
        width = width,
        child = row,
        action_btn = action_btn,
        on_tap = on_manage,
        frame_opts = {
            padding_left = pad_h,
            padding_right = pad_h,
            padding_top = pad_v,
            padding_bottom = pad_v,
        },
    })
end

local function buildHomeViewClass(deps)
    local View = deps.FocusManager:extend {
        covers_fullscreen = true,
        tab = "search",
        page = 1,
        on_open_book = nil,
    }

    function View:init()
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new { w = sw, h = sh }
        self.key_events = {
            Close = { { "Back" }, { "Escape" } },
            NextPage = { { "RPgFwd" }, { "LPgFwd" } },
            PrevPage = { { "RPgBack" }, { "LPgBack" } },
        }
        self.ges_events = {
            SwipeNav = {
                deps.GestureRange:new {
                    ges = "swipe",
                    range = function()
                        return self.dimen
                    end,
                },
            },
        }
        self:buildLayout()
    end

    function View:switchTab(tab_name)
        if self.tab ~= tab_name then
            self.tab = tab_name
            self.page = 1
            self:refresh()
        end
    end

    function View:openSearch(initial_query)
        SearchDialog.show(self.on_open_book, nil, {
            initial_query = initial_query,
            on_history_changed = function()
                self:refresh()
            end,
        })
    end

    function View:runQuickSearch(query)
        SearchDialog.executeSearch(query, self.on_open_book, nil, {
            on_history_changed = function()
                self:refresh()
            end,
        })
    end

    function View:buildWelcomeBanner(content_w)
        if Settings:isWelcomeSeen() then
            return nil
        end
        local sc = deps.sc
        local btn_w = sc(92)
        local pad_h = sc(10)
        local text_w = math.max(sc(140), content_w - (pad_h * 2) - btn_w - sc(10) - sc(2))
        local tip = deps.TextBoxWidget:new {
            text = "新手上路：直接點下方書名試搜，或點右上角「說明」看 3 步驟教學！",
            face = deps.getFace(17, false),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            width = text_w,
            alignment = "left",
        }
        local ok_btn = UIKit.createButton(deps, {
            text = "知道了",
            width = btn_w,
            height = sc(38),
            text_font_size = 16,
            min_font_size = 14,
            padding_h = sc(4),
            show_parent = self,
            callback = function()
                Settings:setWelcomeSeen(true)
                self:refresh()
            end,
        })
        return UIKit.createCardFrame(
            deps,
            content_w,
            deps.HorizontalGroup:new {
                align = "center",
                tip,
                deps.HorizontalSpan:new { width = sc(10) },
                ok_btn,
            },
            {
                padding_left = pad_h,
                padding_right = pad_h,
                padding_top = sc(8),
                padding_bottom = sc(8),
                background = deps.Blitbuffer.COLOR_LIGHT_GRAY,
                radius = sc(4),
            }
        )
    end

    function View:buildSearchTab(content_w, enabled_count, total_sources)
        local sc = deps.sc
        local items = { align = "center" }

        -- 醒目搜尋列卡片（整張可點）
        local s_pad_h = sc(14)
        local s_pad_v = sc(12)
        local s_btn_w = sc(96)
        local s_left_w = math.max(sc(140), content_w - (s_pad_h * 2) - s_btn_w - sc(10) - sc(4))
        local search_btn = UIKit.createButton(deps, {
            text = "搜尋",
            width = s_btn_w,
            height = sc(46),
            text_font_size = 19,
            min_font_size = 16,
            primary = true,
            show_parent = self,
            callback = function()
                self:openSearch("")
            end,
        })
        local search_prompt = deps.TextWidget:new {
            text = "輸入書名或作者（繁簡皆可）…",
            face = deps.getFace(19, false),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = s_left_w,
        }
        local search_card = UIKit.createTappableCard(deps, {
            width = content_w,
            child = deps.HorizontalGroup:new {
                align = "center",
                deps.LeftContainer:new {
                    dimen = deps.Geom:new { w = s_left_w, h = search_btn:getSize().h },
                    search_prompt,
                },
                deps.HorizontalSpan:new { width = sc(10) },
                deps.RightContainer:new {
                    dimen = deps.Geom:new { w = s_btn_w, h = search_btn:getSize().h },
                    search_btn,
                },
            },
            action_btn = search_btn,
            on_tap = function()
                self:openSearch("")
            end,
            frame_opts = {
                padding_left = s_pad_h,
                padding_right = s_pad_h,
                padding_top = s_pad_v,
                padding_bottom = s_pad_v,
                bordersize = sc(2),
                color = deps.Blitbuffer.COLOR_BLACK,
                radius = sc(8),
            },
        })

        table.insert(items, search_card)
        table.insert(items, deps.VerticalSpan:new { width = sc(10) })

        -- 搜尋範圍膠囊按鈕
        local scope_btn = UIKit.createButton(deps, {
            text = string.format("搜尋範圍：已啟用 %d / %d 個書源（點此切換）", enabled_count, total_sources),
            width = math.min(content_w, sc(480)),
            height = sc(38),
            text_font_size = 16,
            min_font_size = 14,
            bold = false,
            radius = sc(18),
            border_color = deps.Blitbuffer.COLOR_DARK_GRAY,
            show_parent = self,
            callback = function()
                SettingsDialog.showSourcePicker(function()
                    self:refresh()
                end)
            end,
        })
        table.insert(items, scope_btn)
        table.insert(items, deps.VerticalSpan:new { width = sc(16) })

        -- 最近搜尋（最多顯示 6 個標籤）
        local history = Settings:getSearchHistory()
        if #history > 0 then
            local show_hist = {}
            for i = 1, math.min(#history, 6) do
                table.insert(show_hist, history[i])
            end
            local clear_w = sc(72)
            local lbl_w = math.max(sc(100), content_w - clear_w - sc(8))
            local hist_header = deps.HorizontalGroup:new {
                align = "center",
                deps.LeftContainer:new {
                    dimen = deps.Geom:new { w = lbl_w, h = sc(32) },
                    deps.TextWidget:new {
                        text = "最近搜尋",
                        face = deps.getFace(18, true),
                        bold = true,
                        fgcolor = deps.Blitbuffer.COLOR_BLACK,
                        max_width = lbl_w,
                    },
                },
                deps.HorizontalSpan:new { width = sc(8) },
                deps.RightContainer:new {
                    dimen = deps.Geom:new { w = clear_w, h = sc(32) },
                    UIKit.createButton(deps, {
                        text = "清除",
                        width = clear_w,
                        height = sc(30),
                        text_font_size = 15,
                        min_font_size = 13,
                        bold = false,
                        border_color = deps.Blitbuffer.COLOR_DARK_GRAY,
                        show_parent = self,
                        callback = function()
                            Settings:clearSearchHistory()
                            self:refresh()
                        end,
                    }),
                },
            }
            table.insert(items, hist_header)
            table.insert(items, deps.VerticalSpan:new { width = sc(8) })
            table.insert(
                items,
                UIKit.createTagChips(deps, show_hist, content_w, function(q)
                    self:runQuickSearch(q)
                end, self)
            )
            table.insert(items, deps.VerticalSpan:new { width = sc(18) })
        end

        -- 新手試搜推薦
        table.insert(
            items,
            deps.LeftContainer:new {
                dimen = deps.Geom:new { w = content_w, h = sc(28) },
                deps.TextWidget:new {
                    text = "新手試搜推薦（點一下就能找）",
                    face = deps.getFace(18, true),
                    bold = true,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    max_width = content_w,
                },
            }
        )
        table.insert(items, deps.VerticalSpan:new { width = sc(10) })
        table.insert(
            items,
            UIKit.createTagChips(deps, UIKit.RECOMMENDED_QUERIES, content_w, function(q)
                self:runQuickSearch(q)
            end, self)
        )

        -- 底部狀態列
        local zh_state = Settings:getExpandZhSearch() and "開" or "關"
        local status_text = string.format(
            "下載位置：%s · 繁簡雙向：%s",
            UIKit.shortenPath(Settings:getDownloadDir(), 26),
            zh_state
        )
        local footer = deps.VerticalGroup:new {
            align = "center",
            deps.LineWidget:new {
                dimen = deps.Geom:new { w = content_w, h = sc(1) },
                background = deps.Blitbuffer.COLOR_DARK_GRAY,
            },
            deps.VerticalSpan:new { width = sc(8) },
            deps.TextWidget:new {
                text = status_text,
                face = deps.getFace(16, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                max_width = content_w,
            },
            deps.VerticalSpan:new { width = sc(8) },
        }

        self.total_pages = 1
        return deps.VerticalGroup:new(items), footer
    end

    function View:buildBrowseTab(content_w, body_h, browsable, lib_count)
        local sc = deps.sc
        local card_gap = sc(8)
        local noop = function() end

        local tip_card = nil
        local tip_h = 0
        if lib_count == 0 then
            local tip_btn_w = sc(96)
            local tip_pad = sc(12)
            local tip_left_w = math.max(sc(140), content_w - (tip_pad * 2) - tip_btn_w - sc(10) - sc(2))
            tip_card = UIKit.createCardFrame(
                deps,
                content_w,
                deps.HorizontalGroup:new {
                    align = "center",
                    deps.LeftContainer:new {
                        dimen = deps.Geom:new { w = tip_left_w, h = sc(54) },
                        deps.VerticalGroup:new {
                            align = "left",
                            deps.TextWidget:new {
                                text = "想逛自己的私人書庫嗎？",
                                face = deps.getFace(19, true),
                                bold = true,
                                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                                max_width = tip_left_w,
                            },
                            deps.VerticalSpan:new { width = sc(3) },
                            deps.TextWidget:new {
                                text = "支援 Calibre、Calibre-Web、Kavita 與 Komga",
                                face = deps.getFace(16, false),
                                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                                max_width = tip_left_w,
                            },
                        },
                    },
                    deps.HorizontalSpan:new { width = sc(10) },
                    deps.RightContainer:new {
                        dimen = deps.Geom:new { w = tip_btn_w, h = sc(44) },
                        UIKit.createButton(deps, {
                            text = "去新增",
                            width = tip_btn_w,
                            height = sc(42),
                            text_font_size = 17,
                            min_font_size = 14,
                            show_parent = self,
                            callback = function()
                                self:switchTab("libraries")
                            end,
                        }),
                    },
                },
                {
                    padding_left = tip_pad,
                    padding_right = tip_pad,
                    padding_top = sc(10),
                    padding_bottom = sc(10),
                    background = deps.Blitbuffer.COLOR_LIGHT_GRAY,
                }
            )
            local tsz = tip_card.getSize and tip_card:getSize()
            tip_h = ((tsz and tonumber(tsz.h)) or sc(76)) + card_gap
        end

        local per_page = 1
        if #browsable > 0 then
            local sample = buildShelfCard(deps, content_w, browsable[1], self, noop)
            local ssz = sample and sample.getSize and sample:getSize()
            local sample_h = ((ssz and tonumber(ssz.h)) or sc(100)) + sc(2)
            local avail_h = math.max(sample_h, body_h - tip_h)
            per_page = UIKit.computePerPage(avail_h, sample_h, card_gap)
        end
        self.per_page = per_page

        local paged = UIKit.paginate(browsable, self.page, per_page)
        self.page = paged.page
        self.total_pages = paged.total_pages

        local col = deps.VerticalGroup:new { align = "center" }
        for idx, entry in ipairs(paged.items) do
            local chosen = entry
            table.insert(
                col,
                buildShelfCard(deps, content_w, chosen, self, function()
                    BrowserView.browseSource(chosen.source, nil, self.on_open_book)
                end)
            )
            if idx < #paged.items then
                table.insert(col, deps.VerticalSpan:new { width = card_gap })
            end
        end

        if tip_card then
            if #paged.items > 0 then
                table.insert(col, deps.VerticalSpan:new { width = card_gap })
            end
            table.insert(col, tip_card)
        end

        local footer = nil
        if self.total_pages > 1 then
            footer = UIKit.createFooterPagination(deps, {
                content_w = content_w,
                page = self.page,
                total_pages = self.total_pages,
                show_parent = self,
                on_prev = function()
                    self:onPrevPage()
                end,
                on_next = function()
                    self:onNextPage()
                end,
            })
        end

        return col, footer
    end

    function View:buildLibrariesTab(content_w, body_h, libraries)
        local sc = deps.sc
        if #libraries == 0 then
            self.total_pages = 1
            local empty = deps.VerticalGroup:new {
                align = "center",
                deps.VerticalSpan:new { width = sc(16) },
                UIKit.createCardFrame(
                    deps,
                    content_w,
                    deps.VerticalGroup:new {
                        align = "center",
                        deps.TextWidget:new {
                            text = "尚未新增私人書庫",
                            face = deps.getFace(22, true),
                            bold = true,
                            fgcolor = deps.Blitbuffer.COLOR_BLACK,
                        },
                        deps.VerticalSpan:new { width = sc(10) },
                        deps.TextBoxWidget:new {
                            text = "如果你平常有用 Calibre、Calibre-Web、Kavita 或 Komga 整理電子書，"
                                .. "可以把 OPDS 網址加進來，直接在中文書城逛書庫與下載。",
                            face = deps.getFace(18, false),
                            fgcolor = deps.Blitbuffer.COLOR_BLACK,
                            width = content_w - sc(52),
                            alignment = "center",
                        },
                        deps.VerticalSpan:new { width = sc(18) },
                        UIKit.createButton(deps, {
                            text = "＋ 新增第一個私人書庫",
                            width = math.min(content_w - sc(48), sc(320)),
                            height = sc(50),
                            text_font_size = 19,
                            min_font_size = 16,
                            primary = true,
                            show_parent = self,
                            callback = function()
                                LibraryDialog.showAdd(function()
                                    self:refresh()
                                end)
                            end,
                        }),
                    },
                    { padding = sc(22) }
                ),
            }
            return empty, nil
        end

        local add_btn = UIKit.createButton(deps, {
            text = "＋ 新增私人書庫（OPDS）",
            width = content_w,
            height = sc(46),
            text_font_size = 18,
            min_font_size = 15,
            primary = true,
            show_parent = self,
            callback = function()
                LibraryDialog.showAdd(function()
                    self:refresh()
                end)
            end,
        })

        local card_gap = sc(8)
        local list_h = math.max(sc(160), body_h - add_btn:getSize().h - sc(10))
        local noop = function() end
        local sample = buildLibraryCard(deps, content_w, libraries[1], self, noop, noop)
        local ssz = sample and sample.getSize and sample:getSize()
        local sample_h = ((ssz and tonumber(ssz.h)) or sc(100)) + sc(2)
        local per_page = UIKit.computePerPage(list_h, sample_h, card_gap)
        self.per_page = per_page

        local paged = UIKit.paginate(libraries, self.page, per_page)
        self.page = paged.page
        self.total_pages = paged.total_pages

        local col = deps.VerticalGroup:new {
            align = "center",
            add_btn,
            deps.VerticalSpan:new { width = sc(10) },
        }
        for idx, lib in ipairs(paged.items) do
            local entry = lib
            table.insert(
                col,
                buildLibraryCard(deps, content_w, entry, self, function()
                    local src = Sources.get(Libraries.sourceId(entry))
                    if src then
                        BrowserView.browseSource(src, entry.url, self.on_open_book)
                    else
                        deps.UIManager:show(deps.InfoMessage:new {
                            text = "找不到此書庫來源，請嘗試移除後重新新增。",
                        })
                    end
                end, function()
                    LibraryDialog.showManageLibrary(entry, function(src, url)
                        BrowserView.browseSource(src, url, self.on_open_book)
                    end, function()
                        self:refresh()
                    end)
                end)
            )
            if idx < #paged.items then
                table.insert(col, deps.VerticalSpan:new { width = card_gap })
            end
        end

        local footer = nil
        if self.total_pages > 1 then
            footer = UIKit.createFooterPagination(deps, {
                content_w = content_w,
                page = self.page,
                total_pages = self.total_pages,
                show_parent = self,
                on_prev = function()
                    self:onPrevPage()
                end,
                on_next = function()
                    self:onNextPage()
                end,
            })
        end

        return col, footer
    end

    function View:buildLayout()
        local sc = deps.sc
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new { w = sw, h = sh }

        local side_pad = sc(16)
        local content_w = sw - (side_pad * 2)

        local enabled_count, total_sources = countEnabledSources()
        local browsable = collectBrowsableSources()
        local libraries = Settings:getLibraries()

        local header_block = UIKit.createHeader(deps, {
            content_w = content_w,
            title = "中文書城",
            subtitle = string.format("免費合法中文書 · 已啟用 %d 個書源", enabled_count),
            show_parent = self,
            right_buttons = {
                {
                    text = "說明",
                    width = sc(72),
                    callback = function()
                        GuideView.show()
                    end,
                },
                {
                    text = "設定",
                    width = sc(72),
                    callback = function()
                        SettingsDialog.show(function()
                            self:refresh()
                        end)
                    end,
                },
                {
                    text = "關閉",
                    width = sc(72),
                    callback = function()
                        self:onClose()
                    end,
                },
            },
        })

        local tab_gap = sc(8)
        local tab_specs = {
            { key = "search", label = "找書" },
            { key = "browse", label = string.format("逛書架 (%d)", #browsable) },
            {
                key = "libraries",
                label = (#libraries > 0) and string.format("我的書庫 (%d)", #libraries) or "我的書庫",
            },
        }
        local tab_w = math.floor((content_w - (tab_gap * (#tab_specs - 1))) / #tab_specs)
        local tab_items = { align = "center" }
        for i, spec in ipairs(tab_specs) do
            local w = (i == #tab_specs)
                    and (content_w - (tab_w * (#tab_specs - 1)) - (tab_gap * (#tab_specs - 1)))
                or tab_w
            local target = spec.key
            table.insert(
                tab_items,
                UIKit.createButton(deps, {
                    text = spec.label,
                    width = w,
                    height = sc(42),
                    text_font_size = 19,
                    min_font_size = 15,
                    padding_h = sc(4),
                    primary = (self.tab == target),
                    show_parent = self,
                    callback = function()
                        self:switchTab(target)
                    end,
                })
            )
            if i < #tab_specs then
                table.insert(tab_items, deps.HorizontalSpan:new { width = tab_gap })
            end
        end
        local tab_bar = deps.HorizontalGroup:new(tab_items)

        local footer_h = UIKit.measureFooterHeight(deps, content_w)
        local welcome_bar = self:buildWelcomeBanner(content_w)
        local welcome_h = welcome_bar and (welcome_bar:getSize().h + sc(10)) or 0
        local top_used_h = header_block:getSize().h + sc(8) + tab_bar:getSize().h + sc(10) + welcome_h
        local body_h = math.max(sc(180), sh - top_used_h - footer_h - sc(10))

        local body_widget, footer_widget
        if self.tab == "browse" then
            body_widget, footer_widget = self:buildBrowseTab(content_w, body_h, browsable, #libraries)
        elseif self.tab == "libraries" then
            body_widget, footer_widget = self:buildLibrariesTab(content_w, body_h, libraries)
        else
            body_widget, footer_widget = self:buildSearchTab(content_w, enabled_count, total_sources)
        end

        local main_items = {
            align = "center",
            header_block,
            deps.VerticalSpan:new { width = sc(8) },
            tab_bar,
            deps.VerticalSpan:new { width = sc(10) },
        }
        if welcome_bar then
            table.insert(main_items, welcome_bar)
            table.insert(main_items, deps.VerticalSpan:new { width = sc(10) })
        end
        table.insert(main_items, body_widget)

        self[1] = UIKit.createFullScreenScaffold(
            deps,
            sw,
            sh,
            side_pad,
            deps.VerticalGroup:new(main_items),
            footer_widget
        )
    end

    function View:refresh()
        self:buildLayout()
        deps.UIManager:setDirty(self, "ui")
    end

    function View:onNextPage()
        if self.page < (self.total_pages or 1) then
            self.page = self.page + 1
            self:refresh()
        end
        return true
    end

    function View:onPrevPage()
        if self.page > 1 then
            self.page = self.page - 1
            self:refresh()
        end
        return true
    end

    function View:onSwipeNav(__, ges)
        if not ges or not ges.direction or (self.total_pages or 1) <= 1 then
            return false
        end
        if ges.direction == "west" then
            return self:onNextPage()
        elseif ges.direction == "east" then
            return self:onPrevPage()
        end
        return false
    end

    function View:onClose()
        deps.UIManager:close(self)
        return true
    end

    function View:onShow()
        deps.UIManager:setDirty(self, "ui")
        return true
    end

    function View:onCloseWidget()
        deps.UIManager:setDirty(nil, "ui")
    end

    return View
end

function HomeView.show(on_open_book, opts)
    opts = opts or {}
    local deps = UIKit.loadDeps()
    local View = buildHomeViewClass(deps)
    local view = View:new {
        tab = opts.initial_tab or "search",
        page = 1,
        on_open_book = on_open_book,
    }
    deps.UIManager:show(view)
    return view
end

HomeView._buildHomeViewClass = buildHomeViewClass

return HomeView
