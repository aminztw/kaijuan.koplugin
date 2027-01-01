#!/usr/bin/env python3
"""Generate deterministic lightweight metadata index for KaiJuan's scriptures source.

Includes NO scripture full text — only structured metadata & upstream identifiers for:
1. Bible (1919 Chinese Union Version, Public Domain, 66 books via zh.wikisource.org)
2. Daozang classics (26 verified Traditional Chinese works via zh.wikisource.org)
3. Quran (114 Surahs + official EPUB via QuranEnc.com v1.0.8 + 2 Public Domain Wikisource translations)
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT / "data" / "scriptures_index.json"
GENERATED_AT = "2027-01-01"
QURANENC_VERSION = "1.0.8"

# (code, traditional_title, alias, chapters, summary)
BIBLE_OT_LAW_HISTORY = [
    ("gen", "創世記", "創世紀 Genesis 摩西五經", 50, "舊約首卷，記述創世、洪水與先祖亞伯拉罕至約瑟史蹟"),
    ("exo", "出埃及記", "Exodus 摩西五經", 40, "記述以色列人出埃及、西奈立約與會幕建造"),
    ("lev", "利未記", "Leviticus 摩西五經", 27, "記述祭司制度、獻祭條例與聖潔律法"),
    ("num", "民數記", "Numbers 摩西五經", 36, "記述曠野四十年行程、戶籍數點與律例"),
    ("deu", "申命記", "Deuteronomy 摩西五經", 34, "摩西臨終重申律法與摩押平原講論"),
    ("jos", "約書亞記", "Joshua 歷史書", 24, "記述約書亞率眾渡約旦河、分地與安居"),
    ("jdg", "士師記", "Judges 歷史書", 21, "記述士師時期以色列諸領袖與興衰循環"),
    ("rut", "路得記", "Ruth 歷史書", 4, "記述摩押女子路得忠貞跟隨拿俄米與波阿斯的故事"),
    ("1sa", "撒母耳記上", "1 Samuel 歷史書", 31, "記述撒母耳、掃羅與大衛早年事蹟"),
    ("2sa", "撒母耳記下", "2 Samuel 歷史書", 24, "記述大衛作王統治與王朝興衰"),
    ("1ki", "列王紀上", "1 Kings 歷史書", 22, "記述所羅門建殿與王國南北分裂"),
    ("2ki", "列王紀下", "2 Kings 歷史書", 25, "記述南北二國列王至被擄巴比倫"),
    ("1ch", "歷代志上", "1 Chronicles 歷史書", 29, "從亞當至大衛王的族譜與聖殿籌備"),
    ("2ch", "歷代志下", "2 Chronicles 歷史書", 36, "記述所羅門至猶大被擄與波斯王詔書"),
    ("ezr", "以斯拉記", "Ezra 歷史書", 10, "記述被擄歸回與重建聖殿"),
    ("neh", "尼希米記", "Nehemiah 歷史書", 13, "記述重建耶路撒冷城牆與宗教改革"),
    ("est", "以斯帖記", "Esther 歷史書", 10, "記述波斯王后以斯帖拯救同胞的經過"),
]

BIBLE_OT_POETRY = [
    ("job", "約伯記", "Job 詩歌智慧書", 42, "探討義人受苦、信仰考驗與上帝主權"),
    ("psa", "詩篇", "Psalms 詩歌智慧書", 150, "一百五十篇讚美、祈禱、哀歌與感恩詩集"),
    ("pro", "箴言", "Proverbs 詩歌智慧書", 31, "集結智慧格言與處世教導"),
    ("ecc", "傳道書", "Ecclesiastes 詩歌智慧書", 12, "反思人生虛空、時機與敬畏上主之道"),
    ("sng", "雅歌", "Song of Solomon 詩歌智慧書", 8, "抒情詩集，詠嘆忠貞愛戀"),
]

BIBLE_OT_PROPHETS = [
    ("isa", "以賽亞書", "Isaiah 大先知書", 66, "宣告審判、安慰與未來救贖應許"),
    ("jer", "耶利米書", "Jeremiah 大先知書", 52, "猶大末期先知耶利米之警誡與新約應許"),
    ("lam", "耶利米哀歌", "Lamentations 大先知書", 5, "悼念耶路撒冷傾覆之五首哀詩"),
    ("ezk", "以西結書", "Ezekiel 大先知書", 48, "巴比倫被擄期間之異象、審判與復興"),
    ("dan", "但以理書", "Daniel 大先知書", 12, "記述但以理在巴比倫的忠信與異象"),
    ("hos", "何西阿書", "Hosea 小先知書", 14, "以婚姻比喻上主對子民不離不棄的愛"),
    ("jol", "約珥書", "Joel 小先知書", 3, "藉蝗災呼籲悔改並預言靈的澆灌"),
    ("amo", "阿摩司書", "Amos 小先知書", 9, "疾呼公平公義、責備社會壓迫"),
    ("oba", "俄巴底亞書", "Obadiah 小先知書", 1, "舊約最短書卷，論以東受審與復興"),
    ("jon", "約拿書", "Jonah 小先知書", 4, "記述約拿前往尼尼微宣講悔改"),
    ("mic", "彌迦書", "Micah 小先知書", 7, "闡明行公義、好憐憫、存謙卑之心"),
    ("nah", "那鴻書", "Nahum 小先知書", 3, "預言尼尼微城傾覆"),
    ("hab", "哈巴谷書", "Habakkuk 小先知書", 3, "先知與上主對話：義人必因信得生"),
    ("zep", "西番雅書", "Zephaniah 小先知書", 3, "宣告耶和華的日子與餘民復興"),
    ("hag", "哈該書", "Haggai 小先知書", 2, "鼓勵歸回百姓重建聖殿"),
    ("zec", "撒迦利亞書", "Zechariah 小先知書", 14, "藉夜間異象鼓勵重建與盼望彌賽亞"),
    ("mal", "瑪拉基書", "Malachi 小先知書", 4, "舊約末卷，論敬拜、立約與先鋒來臨"),
]

BIBLE_NT_GOSPELS = [
    ("mat", "馬太福音", "Matthew 四福音 新約", 28, "記述耶穌家譜、登山寶訓、比喻與復活"),
    ("mrk", "馬可福音", "Mark 四福音 新約", 16, "節奏明快地記述耶穌事工、神蹟與受難"),
    ("luk", "路加福音", "Luke 四福音 新約", 24, "詳述耶穌降生、憐憫世人與救恩普世性"),
    ("jhn", "約翰福音", "John 四福音 新約", 21, "以道成肉身與七個神蹟彰顯耶穌神性"),
    ("act", "使徒行傳", "Acts 新約歷史", 28, "記述聖靈降臨、初代教會與保羅宣教"),
]

BIBLE_NT_EPISTLES = [
    ("rom", "羅馬書", "Romans 保羅書信", 16, "系統闡明因信稱義、恩典與新生命"),
    ("1co", "哥林多前書", "1 Corinthians 保羅書信", 16, "回應教會合一、恩賜與愛的頌歌"),
    ("2co", "哥林多後書", "2 Corinthians 保羅書信", 13, "保羅論及軟弱中的剛強與和好職分"),
    ("gal", "加拉太書", "Galatians 保羅書信", 6, "論述福音自由、信心與聖靈果子"),
    ("eph", "以弗所書", "Ephesians 保羅書信", 6, "論教會合一、新造的人與屬靈軍裝"),
    ("php", "腓立比書", "Philippians 保羅書信", 4, "喜樂書信，勉勵謙卑效法基督"),
    ("col", "歌羅西書", "Colossians 保羅書信", 4, "高舉基督超越萬有與門徒生活"),
    ("1th", "帖撒羅尼迦前書", "1 Thessalonians 保羅書信", 5, "堅固信德並安慰等候主再來之信徒"),
    ("2th", "帖撒羅尼迦後書", "2 Thessalonians 保羅書信", 3, "釐清主再來之前兆與勤勉操守"),
    ("1ti", "提摩太前書", "1 Timothy 教牧書信", 6, "教導年輕牧者治理教會與持守真道"),
    ("2ti", "提摩太後書", "2 Timothy 教牧書信", 4, "保羅遺書，勸勉忠心傳承與忍耐到底"),
    ("tit", "提多書", "Titus 教牧書信", 3, "指導克里特教會建立長老與善行見證"),
    ("phm", "腓利門書", "Philemon 保羅書信", 1, "保羅為阿尼西母代求接納之短函"),
    ("heb", "希伯來書", "Hebrews 普通書信", 13, "闡明基督為至高大祭司與信心偉人見證"),
    ("jas", "雅各書", "James 普通書信", 5, "強調信心與行為並行、勒住舌頭與智慧"),
    ("1pe", "彼得前書", "1 Peter 普通書信", 5, "勉勵患難中信徒活出盼望與聖潔"),
    ("2pe", "彼得後書", "2 Peter 普通書信", 3, "警誡假師傅並堅定等候新天新地"),
    ("1jn", "約翰一書", "1 John 普通書信", 5, "闡釋神就是愛、光明行止與永生確據"),
    ("2jn", "約翰二書", "2 John 普通書信", 1, "勸勉在真理與愛中彼此相愛"),
    ("3jn", "約翰三書", "3 John 普通書信", 1, "稱許該猶接待宣教同工"),
    ("jud", "猶大書", "Jude 普通書信", 1, "敦促為從前一次交付的真道竭力爭辯"),
    ("rev", "啟示錄", "Revelation 預言書", 22, "新約末卷，以異象啟示基督得勝與新耶路撒冷"),
]

# (id, group, title, alias, authors, mode, summary)
# Verified on zh.wikisource.org: 19 full-text pages (wiki_html) + 7 multi-page works (ws_epub)
DAOZANG_ITEMS = [
    # dao_liturgy (10, all wiki_html)
    ("dao_qingjing", "dao_liturgy", "太上老君說常清靜經", "清靜經 清静经 道藏 科儀", "道教經典（公有領域）", "wiki_html", "道教日常誦讀要典，闡述清靜無為、遣欲澄心之法"),
    ("dao_ganying", "dao_liturgy", "太上感應篇", "感應篇 感应篇 善書 道藏", "道教經典（公有領域）", "wiki_html", "道教著名勸善經典，論禍福報應與修德積善"),
    ("dao_beidou", "dao_liturgy", "太上玄靈北斗本命延生真經", "北斗真經 北斗經 道藏", "道教經典（公有領域）", "wiki_html", "道教禮拜北斗七星、祈求延生消災之重要經典"),
    ("dao_yushu", "dao_liturgy", "九天應元雷聲普化天尊玉樞寶經", "玉樞寶經 玉枢宝经 雷祖經 道藏", "道教經典（公有領域）", "wiki_html", "神霄雷法核心寶經，闡揚天尊說法與濟世之道"),
    ("dao_sanguan", "dao_liturgy", "太上三元賜福赦罪解厄消災延生保命妙經", "三官經 三官妙經 三元經 道藏", "道教經典（公有領域）", "wiki_html", "崇奉天地水三官大帝之誦持經典"),
    ("dao_yinzhi", "dao_liturgy", "文昌帝君陰騭文", "陰騭文 阴骘文 文昌 善書", "道教經典（公有領域）", "wiki_html", "勸世修善之名篇，流傳廣泛"),
    ("dao_jueshi", "dao_liturgy", "關聖帝君覺世真經", "覺世真經 觉世真经 關帝經", "道教經典（公有領域）", "wiki_html", "以忠孝節義勸人向善之民間經典"),
    ("dao_duren", "dao_liturgy", "靈寶無量度人上品妙經", "度人經 度人上品妙經 靈寶 道藏", "正統道藏洞真部（公有領域）", "wiki_html", "《正統道藏》洞真部首經，道教靈寶派核心經典"),
    ("dao_yuhuang", "dao_liturgy", "高上玉皇本行集經", "玉皇經 玉皇本行集經 道藏", "道教經典（公有領域）", "wiki_html", "記述玉皇大帝修行證果與神格本行之經典"),
    ("dao_xinyin", "dao_liturgy", "玉皇心印妙經", "心印經 高上玉皇心印妙經 內丹", "道教經典（公有領域）", "wiki_html", "篇幅精煉之修煉要訣，闡述精氣神三寶"),
    # dao_alchemy (11: 9 wiki_html + 2 ws_epub)
    ("dao_huangting_nei", "dao_alchemy", "黃庭內景經", "黃庭經 黄庭内景经 存思 道藏", "上清派經典（公有領域）", "wiki_html", "詳述人身臟腑諸神與內修存思之歌訣"),
    ("dao_huangting_wai", "dao_alchemy", "黃庭外景經", "黃庭經 黄庭外景经 養生 道藏", "道教經典（公有領域）", "wiki_html", "以七言韻文論述養生修真與保精固神"),
    ("dao_yinfu", "dao_alchemy", "黃帝陰符經", "陰符經 阴符经 道藏", "道教經典（公有領域）", "wiki_html", "言簡意賅之哲理丹經，論天道與人心機變"),
    ("dao_wuzhen", "dao_alchemy", "悟真篇", "悟真篇 張伯端 內丹 道藏", "張伯端（宋，公有領域）", "wiki_html", "南宗內丹代表作，與《參同契》並稱丹經之祖"),
    ("dao_zhonglu", "dao_alchemy", "鍾呂傳道集", "鐘呂傳道集 內丹 呂洞賓", "鍾離權、呂洞賓 託名（公有領域）", "wiki_html", "問答體內丹要典，系統闡述金丹修煉次第"),
    ("dao_jinhua", "dao_alchemy", "太乙金華宗旨", "金華宗旨 金华宗旨 回光", "呂祖 託名（公有領域）", "wiki_html", "闡發回光守中之內修方法"),
    ("dao_zuowang", "dao_alchemy", "坐忘論", "坐忘論 司馬承禎 道藏", "司馬承禎（唐，公有領域）", "wiki_html", "唐代道教修心要著，提出七階漸修之法"),
    ("dao_tianyin", "dao_alchemy", "天隱子", "天隱子 司馬承禎 道藏", "司馬承禎 傳（唐，公有領域）", "wiki_html", "簡論易簡漸門、齋戒安處之修養心法"),
    ("dao_neiguan", "dao_alchemy", "太上老君內觀經", "內觀經 内观经 道藏", "唐代道教經典（公有領域）", "wiki_html", "融匯道佛思想，論靜心內觀與去妄存真"),
    ("dao_cantongqi", "dao_alchemy", "周易參同契", "參同契 参同契 魏伯陽 萬古丹經王", "魏伯陽（東漢，公有領域）", "ws_epub", "被譽為萬古丹經王，融合周易、黃老與爐火內丹"),
    ("dao_xingming", "dao_alchemy", "性命圭旨", "性命圭旨 性命雙修 內丹", "尹真人弟子 傳（明，公有領域）", "ws_epub", "明代性命雙修圖文經典（維基文庫打包 EPUB）"),
    # dao_classics (7, all ws_epub)
    ("dao_daodejing", "dao_classics", "道德經", "老子 道德真經 道家 道藏", "老子（先秦，公有領域）", "ws_epub", "道家哲學核心經典，闡述道法自然、無為而治與人生智慧"),
    ("dao_zhuangzi", "dao_classics", "莊子", "南華真經 南華經 莊周 道家 道藏", "莊周（先秦，公有領域）", "ws_epub", "道家重要典籍，又稱《南華真經》，以寓言展現逍遙遊與齊物思想"),
    ("dao_baopuzi", "dao_classics", "抱朴子", "抱朴子 葛洪 內篇 外篇 道藏", "葛洪（東晉，公有領域）", "ws_epub", "集魏晉道教養生、神仙理論與儒家倫理之大成"),
    ("dao_huainanzi", "dao_classics", "淮南子", "淮南子 劉安 道家 雜家", "劉安 等（西漢，公有領域）", "ws_epub", "以道家思想融會諸子學說之漢代鉅著"),
    ("dao_huashu", "dao_classics", "化書", "化書 譚峭 道藏", "譚峭（五代，公有領域）", "ws_epub", "以道化、術化、德化、仁化等六化論宇宙人生"),
    ("dao_guanyinzi", "dao_classics", "關尹子", "關尹子 文始真經 道藏", "尹喜 託名（公有領域）", "ws_epub", "又名《文始真經》，以九篇闡述道體玄思"),
    ("dao_wenzi", "dao_classics", "文子", "文子 通玄真經 道家", "文子（公有領域）", "ws_epub", "又名《通玄真經》，發揮老子學說與治世之道"),
]

# All 114 Quran Surahs: (sura_num, traditional_zh_title, arabic_translit, verse_count, revelation)
QURAN_SURAS = [
    (1, "開端章", "Al-Fatihah", 7, "麥加"),
    (2, "黃牛章", "Al-Baqarah", 286, "麥地那"),
    (3, "儀姆蘭的家屬章", "Ali 'Imran", 200, "麥地那"),
    (4, "婦女章", "An-Nisa", 176, "麥地那"),
    (5, "筵席章", "Al-Ma'idah", 120, "麥地那"),
    (6, "牲畜章", "Al-An'am", 165, "麥加"),
    (7, "高處章", "Al-A'raf", 206, "麥加"),
    (8, "戰利品章", "Al-Anfal", 75, "麥地那"),
    (9, "懺悔章", "At-Tawbah", 129, "麥地那"),
    (10, "優努斯章", "Yunus", 109, "麥加"),
    (11, "呼德章", "Hud", 123, "麥加"),
    (12, "優素福章", "Yusuf", 111, "麥加"),
    (13, "雷霆章", "Ar-Ra'd", 43, "麥地那"),
    (14, "易卜拉欣章", "Ibrahim", 52, "麥加"),
    (15, "石谷章", "Al-Hijr", 99, "麥加"),
    (16, "蜜蜂章", "An-Nahl", 128, "麥加"),
    (17, "夜行章", "Al-Isra", 111, "麥加"),
    (18, "山洞章", "Al-Kahf", 110, "麥加"),
    (19, "麥爾彥章", "Maryam", 98, "麥加"),
    (20, "塔哈章", "Taha", 135, "麥加"),
    (21, "眾先知章", "Al-Anbiya", 112, "麥加"),
    (22, "朝覲章", "Al-Hajj", 78, "麥地那"),
    (23, "信士章", "Al-Mu'minun", 118, "麥加"),
    (24, "光明章", "An-Nur", 64, "麥地那"),
    (25, "準則章", "Al-Furqan", 77, "麥加"),
    (26, "眾詩人章", "Ash-Shu'ara", 227, "麥加"),
    (27, "螞蟻章", "An-Naml", 93, "麥加"),
    (28, "故事章", "Al-Qasas", 88, "麥加"),
    (29, "蜘蛛章", "Al-'Ankabut", 69, "麥加"),
    (30, "羅馬人章", "Ar-Rum", 60, "麥加"),
    (31, "魯格曼章", "Luqman", 34, "麥加"),
    (32, "叩頭章", "As-Sajdah", 30, "麥加"),
    (33, "同盟軍章", "Al-Ahzab", 73, "麥地那"),
    (34, "賽伯邑章", "Saba", 54, "麥加"),
    (35, "創造者章", "Fatir", 45, "麥加"),
    (36, "雅辛章", "Ya-Sin", 83, "麥加"),
    (37, "列班者章", "As-Saffat", 182, "麥加"),
    (38, "薩德章", "Sad", 88, "麥加"),
    (39, "隊伍章", "Az-Zumar", 75, "麥加"),
    (40, "赦宥者章", "Ghafir", 85, "麥加"),
    (41, "奉綏來特章", "Fussilat", 54, "麥加"),
    (42, "協商章", "Ash-Shura", 53, "麥加"),
    (43, "金飾章", "Az-Zukhruf", 89, "麥加"),
    (44, "煙霧章", "Ad-Dukhan", 59, "麥加"),
    (45, "屈膝章", "Al-Jathiyah", 37, "麥加"),
    (46, "沙丘章", "Al-Ahqaf", 35, "麥加"),
    (47, "穆罕默德章", "Muhammad", 38, "麥地那"),
    (48, "勝利章", "Al-Fath", 29, "麥地那"),
    (49, "寢室章", "Al-Hujurat", 18, "麥地那"),
    (50, "戛弗章", "Qaf", 45, "麥加"),
    (51, "播種者章", "Adh-Dhariyat", 60, "麥加"),
    (52, "山岳章", "At-Tur", 49, "麥加"),
    (53, "星宿章", "An-Najm", 62, "麥加"),
    (54, "月亮章", "Al-Qamar", 55, "麥加"),
    (55, "至仁主章", "Ar-Rahman", 78, "麥地那"),
    (56, "大事章", "Al-Waqi'ah", 96, "麥加"),
    (57, "鐵章", "Al-Hadid", 29, "麥地那"),
    (58, "辯訴者章", "Al-Mujadila", 22, "麥地那"),
    (59, "放逐章", "Al-Hashr", 24, "麥地那"),
    (60, "受考驗的婦人章", "Al-Mumtahanah", 13, "麥地那"),
    (61, "列陣章", "As-Saff", 14, "麥地那"),
    (62, "聚禮章", "Al-Jumu'ah", 11, "麥地那"),
    (63, "偽信者章", "Al-Munafiqun", 11, "麥地那"),
    (64, "相欺章", "At-Taghabun", 18, "麥地那"),
    (65, "離婚章", "At-Talaq", 12, "麥地那"),
    (66, "禁戒章", "At-Tahrim", 12, "麥地那"),
    (67, "國權章", "Al-Mulk", 30, "麥加"),
    (68, "筆章", "Al-Qalam", 52, "麥加"),
    (69, "真災章", "Al-Haqqah", 52, "麥加"),
    (70, "天梯章", "Al-Ma'arij", 44, "麥加"),
    (71, "努哈章", "Nuh", 28, "麥加"),
    (72, "精靈章", "Al-Jinn", 28, "麥加"),
    (73, "披衣的人章", "Al-Muzzammil", 20, "麥加"),
    (74, "蓋被的人章", "Al-Muddaththir", 56, "麥加"),
    (75, "復活章", "Al-Qiyamah", 40, "麥加"),
    (76, "人章", "Al-Insan", 31, "麥地那"),
    (77, "天使章", "Al-Mursalat", 50, "麥加"),
    (78, "消息章", "An-Naba", 40, "麥加"),
    (79, "急掣的章", "An-Nazi'at", 46, "麥加"),
    (80, "皺眉章", "'Abasa", 42, "麥加"),
    (81, "黯黮章", "At-Takwir", 29, "麥加"),
    (82, "破裂章", "Al-Infitar", 19, "麥加"),
    (83, "稱量不公章", "Al-Mutaffifin", 36, "麥加"),
    (84, "綻裂章", "Al-Inshiqaq", 25, "麥加"),
    (85, "十二宮章", "Al-Buruj", 22, "麥加"),
    (86, "啟明星章", "At-Tariq", 17, "麥加"),
    (87, "至尊章", "Al-A'la", 19, "麥加"),
    (88, "大災章", "Al-Ghashiyah", 26, "麥加"),
    (89, "黎明章", "Al-Fajr", 30, "麥加"),
    (90, "地方章", "Al-Balad", 20, "麥加"),
    (91, "太陽章", "Ash-Shams", 15, "麥加"),
    (92, "黑夜章", "Al-Layl", 21, "麥加"),
    (93, "上午章", "Ad-Duhaa", 11, "麥加"),
    (94, "開拓章", "Ash-Sharh", 8, "麥加"),
    (95, "無花果章", "At-Tin", 8, "麥加"),
    (96, "血塊章", "Al-'Alaq", 19, "麥加"),
    (97, "高貴章", "Al-Qadr", 5, "麥加"),
    (98, "明證章", "Al-Bayyinah", 8, "麥地那"),
    (99, "地震章", "Az-Zalzalah", 8, "麥地那"),
    (100, "奔馳的馬隊章", "Al-'Adiyat", 11, "麥加"),
    (101, "大難章", "Al-Qari'ah", 11, "麥加"),
    (102, "爭勝章", "At-Takathur", 8, "麥加"),
    (103, "時光章", "Al-'Asr", 3, "麥加"),
    (104, "誹謗者章", "Al-Humazah", 9, "麥加"),
    (105, "象章", "Al-Fil", 5, "麥加"),
    (106, "古萊氏章", "Quraysh", 4, "麥加"),
    (107, "什物章", "Al-Ma'un", 7, "麥加"),
    (108, "多福章", "Al-Kawthar", 3, "麥加"),
    (109, "不信道的人們章", "Al-Kafirun", 6, "麥加"),
    (110, "援助章", "An-Nasr", 3, "麥地那"),
    (111, "火焰章", "Al-Masad", 5, "麥加"),
    (112, "忠誠章", "Al-Ikhlas", 4, "麥加"),
    (113, "曙光章", "Al-Falaq", 5, "麥加"),
    (114, "世人章", "An-Nas", 6, "麥加"),
]


def build_items() -> list[dict]:
    items: list[dict] = []

    bible_groups = [
        ("ot_law_history", BIBLE_OT_LAW_HISTORY),
        ("ot_poetry", BIBLE_OT_POETRY),
        ("ot_prophets", BIBLE_OT_PROPHETS),
        ("nt_gospels", BIBLE_NT_GOSPELS),
        ("nt_epistles", BIBLE_NT_EPISTLES),
    ]
    bible_featured_codes = {"gen", "psa", "pro", "mat", "jhn", "rom", "rev"}
    idx = 1
    for group, rows in bible_groups:
        for code, title, alias, chapters, summary in rows:
            entry = {
                "id": f"bible_{idx:02d}_{code}",
                "tradition": "bible",
                "group": group,
                "title": title,
                "alias": f"{alias} 聖經 和合本",
                "authors": "1919 官話和合本（公有領域）",
                "mode": "wiki_html",
                "page_title": f"聖經 (和合本)/{title}",
                "chapters": chapters,
                "summary": f"{summary}（共 {chapters} 章）",
            }
            if code in bible_featured_codes:
                entry["featured"] = True
            items.append(entry)
            idx += 1

    for item_id, group, title, alias, authors, mode, summary in DAOZANG_ITEMS:
        items.append({
            "id": item_id,
            "tradition": "daozang",
            "group": group,
            "title": title,
            "alias": alias,
            "authors": authors,
            "mode": mode,
            "page_title": title,
            "summary": summary,
        })

    # Quran editions (full official EPUB + 2 public domain Wikisource translations)
    items.extend([
        {
            "id": "quran_full_suliman",
            "tradition": "quran",
            "group": "quran_editions",
            "title": f"古蘭經（全 114 章・蘇萊曼審訂版 v{QURANENC_VERSION}）",
            "alias": "可蘭經 古兰经 Quran 全本 EPUB 馬堅 蘇萊曼",
            "authors": "穆罕默德・馬堅 譯／蘇萊曼 審訂（QuranEnc.com）",
            "mode": "direct_epub",
            "download_url": "https://quranenc.com/downloads/epub/chinese_suliman.epub",
            "file_size": 1535375,
            "edition": "chinese_suliman",
            "version": QURANENC_VERSION,
            "summary": "QuranEnc.com 官方原檔 EPUB（約 1.5 MB），含完整 114 章，未經改動直接下載閱讀",
        },
        {
            "id": "quran_ws_jijuemi",
            "tradition": "quran",
            "group": "quran_editions",
            "title": "漢譯古蘭經（民國文言版）",
            "alias": "可蘭經 古兰经 姬覺彌 文言 民國 公有領域",
            "authors": "姬覺彌 等譯（1931 公有領域）",
            "mode": "ws_epub",
            "page_title": "漢譯古蘭經",
            "summary": "上海廣倉學宭刊印之早期文言譯本（維基文庫即時打包 EPUB）",
        },
        {
            "id": "quran_ws_madexin",
            "tradition": "quran",
            "group": "quran_editions",
            "title": "寶命真經直解（清代前五卷）",
            "alias": "可蘭經 古兰经 馬德新 馬初複 清代 公有領域",
            "authors": "馬德新 譯解（清代公有領域）",
            "mode": "ws_epub",
            "page_title": "寶命真經直解",
            "summary": "清代回族學者馬德新漢譯經典，現存前五卷（維基文庫即時打包 EPUB）",
        },
    ])

    for num, zh_title, translit, verses, rev in QURAN_SURAS:
        if num <= 30:
            group = "quran_sura_1_30"
        elif num <= 60:
            group = "quran_sura_31_60"
        elif num <= 90:
            group = "quran_sura_61_90"
        else:
            group = "quran_sura_91_114"
        items.append({
            "id": f"quran_sura_{num:03d}",
            "tradition": "quran",
            "group": group,
            "title": f"第 {num} 章 {zh_title}（{translit}）",
            "alias": f"古蘭經 古兰经 可蘭經 Quran Surah {num} {translit} {zh_title}",
            "authors": "穆罕默德・馬堅 譯／蘇萊曼 審訂（QuranEnc.com）",
            "mode": "quranenc_sura",
            "edition": "chinese_suliman",
            "version": QURANENC_VERSION,
            "sura": num,
            "chapters": verses,
            "summary": f"{rev}啟示・共 {verses} 節（取自 QuranEnc.com v{QURANENC_VERSION} 原文）",
        })

    return items


def validate(data: dict) -> list[str]:
    errors: list[str] = []
    items = data.get("items")
    if not isinstance(items, list):
        return ["items must be a list"]
    if data.get("total") != len(items):
        errors.append(f"total mismatch: total={data.get('total')} len={len(items)}")
    if data.get("schema_version") != 1:
        errors.append(f"schema_version must be 1, got {data.get('schema_version')}")

    seen_ids: set[str] = set()
    counts = {"bible": 0, "daozang": 0, "quran": 0}
    valid_modes = {"wiki_html", "ws_epub", "direct_epub", "quranenc_sura"}

    for item in items:
        iid = item.get("id", "")
        if not iid or iid in seen_ids:
            errors.append(f"duplicate or empty id: {iid}")
        seen_ids.add(iid)
        trad = item.get("tradition")
        if trad not in counts:
            errors.append(f"invalid tradition on {iid}: {trad}")
        else:
            counts[trad] += 1
        mode = item.get("mode")
        if mode not in valid_modes:
            errors.append(f"invalid mode on {iid}: {mode}")
        if not item.get("title"):
            errors.append(f"missing title on {iid}")
        if mode in ("wiki_html", "ws_epub") and not item.get("page_title"):
            errors.append(f"missing page_title on {iid}")
        if mode == "direct_epub" and not str(item.get("download_url", "")).startswith("https://"):
            errors.append(f"invalid download_url on {iid}")
        if mode == "quranenc_sura" and not (1 <= int(item.get("sura", 0)) <= 114):
            errors.append(f"invalid sura on {iid}")

    if counts["bible"] != 66:
        errors.append(f"expected 66 bible books, got {counts['bible']}")
    if counts["daozang"] != 28:
        errors.append(f"expected 28 daozang items, got {counts['daozang']}")
    if counts["quran"] != 117:
        errors.append(f"expected 117 quran items (3 editions + 114 suras), got {counts['quran']}")
    return errors


def main() -> int:
    items = build_items()
    data = {
        "schema_version": 1,
        "generated_at": GENERATED_AT,
        "total": len(items),
        "items": items,
    }
    errors = validate(data)
    if errors:
        for e in errors:
            print("ERROR:", e, file=sys.stderr)
        return 1

    if "--check" in sys.argv[1:]:
        if not OUT_PATH.exists():
            print(f"ERROR: {OUT_PATH} does not exist", file=sys.stderr)
            return 1
        existing = json.loads(OUT_PATH.read_text(encoding="utf-8"))
        ex_errors = validate(existing)
        if ex_errors:
            for e in ex_errors:
                print("ERROR:", e, file=sys.stderr)
            return 1
        print(f"OK: {OUT_PATH} valid ({existing['total']} items: 66 bible + 28 daozang + 117 quran)")
        return 0

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {OUT_PATH} ({data['total']} items: 66 bible + 28 daozang + 117 quran)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
