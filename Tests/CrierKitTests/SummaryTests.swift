import Foundation
import Testing

@testable import CrierKit

// SummaryTests covers stripping markup, decoding character references, trimming feed tails, and capping length.
struct SummaryTests {
    // plain drops tags, scripts, and styles, decodes references, and collapses whitespace.
    @Test func plain() {
        #expect(Summary.plain("<p>One <b>two</b>.</p><p>Three<br/>four</p>") == "One two. Three four")
        #expect(Summary.plain("<P>Upper</P><Div>case</Div>") == "Upper case")
        #expect(Summary.plain("<script>alert(1)\n</script>Kept<style>p{}</style>") == "Kept")
        #expect(Summary.plain("  ") == "")
    }

    // decode reads named, decimal, and hex references, and leaves unknown or unfinished ones as written.
    @Test func decode() {
        #expect(Summary.decode("Fish &amp; chips") == "Fish & chips")
        #expect(Summary.decode("It&#8217;s &#x2014; &ldquo;on&rdquo;") == "It\u{2019}s — \u{201C}on\u{201D}")
        #expect(Summary.decode("AT&T &bogus; & more &") == "AT&T &bogus; & more &")
        #expect(Summary.decode("&#xZZ; &#;") == "&#xZZ; &#;")
    }

    // make trims the links feeds add, drops text that only repeats the title, and returns nil when nothing is left.
    @Test func make() {
        #expect(Summary.make("<p>Rates rose.</p> Continue reading...", title: "Fed") == "Rates rose.")
        #expect(Summary.make("Rates rose and markets fell [&#8230;]", title: "Fed") == "Rates rose and markets fell…")
        #expect(
            Summary.make("<p>Rates rose.</p><p>The post <a>Fed</a> appeared first on Blog.</p>", title: "Fed")
                == "Rates rose.")
        #expect(Summary.make("<a href=\"x\">Fed raises rates</a> Reuters", title: "Fed raises rates") == nil)
        #expect(Summary.make("<img src=\"x\">", title: "Fed") == nil)
        #expect(Summary.make("Kept", title: "") == "Kept")
    }

    // cap keeps three sentences, skips abbreviations and initials, and cuts a long run at a word.
    @Test func cap() {
        #expect(Summary.cap("One. Two! Three? Four.") == "One. Two! Three?")
        #expect(
            Summary.cap("Mr. Smith met Dr. Jones. They spoke. J. R. Ewing left. Done.")
                == "Mr. Smith met Dr. Jones. They spoke. J. R. Ewing left.")
        #expect(
            Summary.cap("He said \"Go.\" She went. Then rain. Later sun.") == "He said \"Go.\" She went. Then rain.")
        #expect(
            Summary.cap("Prices rose 3.5 percent. in lower case. Next. Last. Gone.")
                == "Prices rose 3.5 percent. in lower case. Next. Last.")
        #expect(
            Summary.cap("Former Maj. Hasan was held. Capt. Lee spoke. Then rain. Later sun.")
                == "Former Maj. Hasan was held. Capt. Lee spoke. Then rain.")
        let long = Array(repeating: "word", count: 200).joined(separator: " ")
        let capped = Summary.cap(long)
        #expect(capped.count <= Summary.maxLength + 1)
        #expect(capped.hasSuffix("word…"))
    }

    // headlineSummary takes the lead's summary, or the first other story's when the lead has none.
    @Test func headlineSummary() {
        let link = URL(string: "https://example.com/a")!
        let bare = Story(title: "Lead", link: link, outlet: "A", published: nil, sourceID: "feed")
        let told = Story(
            title: "Other", link: URL(string: "https://example.com/b")!, outlet: "B", published: nil, sourceID: "feed",
            summary: "Told.")
        let lead = Story(title: "Lead", link: link, outlet: "A", published: nil, sourceID: "feed", summary: "Lead.")
        #expect(Headline(lead: bare, stories: [bare, told], outlets: [], keywords: []).summary == "Told.")
        #expect(Headline(lead: lead, stories: [lead, told], outlets: [], keywords: []).summary == "Lead.")
        #expect(Headline(lead: bare, stories: [bare], outlets: [], keywords: []).summary == nil)
    }
}
