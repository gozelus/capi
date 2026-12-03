import CapiCore
import XCTest

final class PinyinEngineTests: XCTestCase {
    func testCommonChineseWordsSyllablesAndInitials() {
        let music = PinyinEngine.index(for: "音乐")
        XCTAssertEqual(music.syllables, ["yin", "yue"])
        XCTAssertEqual(music.initials, "yy")
        XCTAssertTrue(music.hasHanCharacters)

        let maps = PinyinEngine.index(for: "地图")
        XCTAssertEqual(maps.syllables, ["di", "tu"])
        XCTAssertEqual(maps.initials, "dt")

        let wecom = PinyinEngine.index(for: "企业微信")
        XCTAssertEqual(wecom.syllables, ["qi", "ye", "wei", "xin"])
        XCTAssertEqual(wecom.initials, "qywx")

        let reminders = PinyinEngine.index(for: "事项")
        XCTAssertEqual(reminders.syllables, ["shi", "xiang"])
        XCTAssertEqual(reminders.initials, "sx")
    }

    func testPolyphoneWordLevelAccuracy() {
        // "重庆" must resolve to "chong qing" (not "zhong qing") via word-level tokenizer
        let chongqing = PinyinEngine.index(for: "重庆")
        XCTAssertEqual(chongqing.syllables, ["chong", "qing"])
        XCTAssertEqual(chongqing.initials, "cq")

        let xian = PinyinEngine.index(for: "西安")
        XCTAssertEqual(xian.syllables, ["xi", "an"])
        XCTAssertEqual(xian.initials, "xa")
    }

    func testMixedASCIIAndChinesePreservesCharacterOffsets() {
        let qqMusic = PinyinEngine.index(for: "QQ音乐")
        XCTAssertEqual(qqMusic.syllables, ["q", "q", "yin", "yue"])
        XCTAssertEqual(qqMusic.initials, "qqyy")
        XCTAssertEqual(qqMusic.tokens.map(\.characterOffset), [0, 1, 2, 3])
        XCTAssertEqual(qqMusic.tokens.map(\.isHan), [false, false, true, true])

        let spaced = PinyinEngine.index(for: "Capi 设置")
        XCTAssertEqual(spaced.syllables, ["c", "a", "p", "i", "she", "zhi"])
        // Space at offset 4 is skipped; "设" is at 5, "置" is at 6
        XCTAssertEqual(spaced.tokens.map(\.characterOffset), [0, 1, 2, 3, 5, 6])
    }

    func testAmbiguousSyllableBoundaryDisambiguation() {
        XCTAssertEqual(PinyinEngine.syllables(for: "方案"), ["fang", "an"])
        XCTAssertEqual(PinyinEngine.syllables(for: "反感"), ["fan", "gan"])
    }

    func testRealMacOSChineseAppNames() {
        XCTAssertEqual(PinyinEngine.syllables(for: "网易云音乐"), ["wang", "yi", "yun", "yin", "yue"])
        XCTAssertEqual(PinyinEngine.syllables(for: "腾讯会议"), ["teng", "xun", "hui", "yi"])
        XCTAssertEqual(PinyinEngine.syllables(for: "剪贴板历史"), ["jian", "tie", "ban", "li", "shi"])
        XCTAssertEqual(PinyinEngine.syllables(for: "系统设置"), ["xi", "tong", "she", "zhi"])
        XCTAssertEqual(PinyinEngine.syllables(for: "活动监视器"), ["huo", "dong", "jian", "shi", "qi"])
        XCTAssertEqual(PinyinEngine.syllables(for: "访达"), ["fang", "da"])
        XCTAssertEqual(PinyinEngine.syllables(for: "银行"), ["yin", "hang"])
        XCTAssertEqual(PinyinEngine.syllables(for: "绿洲"), ["lv", "zhou"])
    }
}
