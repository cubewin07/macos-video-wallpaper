import Foundation
import Testing
@testable import WallpaperCore

struct StudioTests {
    @Test func planTrimsAndLimitsTheCrossfade() throws {
        let plan = try Studio.plan(duration: 48, options: .init(name: "S", trim: .init(start: 4, end: 24), crossfade: 2))
        #expect(plan == Studio.Plan(start: 4, length: 20, crossfade: 2))
        #expect(plan.output == 18)
        // At most a third of the trimmed part fades.
        #expect(try Studio.plan(duration: 3, options: .init(name: "S", crossfade: 5)).crossfade == 1)
        // An out point past the end stops at the end; no trim takes the whole clip.
        #expect(try Studio.plan(duration: 8, options: .init(name: "S", trim: .init(start: 6, end: 99))).length == 2)
        #expect(try Studio.plan(duration: 8, options: .init(name: "S")).length == 8)
    }

    @Test func tooShortIsRefused() {
        #expect(throws: ToolError.self) {
            try Studio.plan(duration: 10, options: .init(name: "S", trim: .init(start: 9.6, end: 10)))
        }
    }

    @Test func crossfadeEndsOnTheFrameItStartsWith() throws {
        let plan = Studio.Plan(start: 4, length: 20, crossfade: 2)
        let graph = Studio.filter(plan, fps: 30, height: 1080)
        #expect(graph.hasPrefix("[0:v]trim=start=4.000:duration=20.000,setpts=PTS-STARTPTS,fps=30,scale=-2:1080:flags=lanczos,setsar=1,format=yuv420p,split[a][b];"))
        // The body starts 2 s in; over its last 2 s (from 16 s) it fades into the opening 2 s,
        // whose last frame is the body's first.
        #expect(graph.contains("[a]trim=start=2.000,setpts=PTS-STARTPTS[body]"))
        #expect(graph.contains("[b]trim=duration=2.000,setpts=PTS-STARTPTS[head]"))
        #expect(graph.hasSuffix("[body][head]xfade=transition=fade:duration=2.000:offset=16.000[out]"))
    }

    @Test func plainCutAndOddHeights() {
        let graph = Studio.filter(Studio.Plan(start: 0, length: 8, crossfade: 0), fps: 60, height: 1081)
        #expect(graph == "[0:v]trim=start=0.000:duration=8.000,setpts=PTS-STARTPTS,fps=60,scale=-2:1082:flags=lanczos,setsar=1,format=yuv420p[out]")
        #expect(!Studio.filter(Studio.Plan(start: 0, length: 8, crossfade: 0), fps: 30, height: nil).contains("scale"))
    }

    @Test func cropFollowsTheFocus() {
        let (x, y) = Studio.cropOffsets(.init(x: 0.25, y: 0.5))
        #expect(x == #"clip(0.25*iw-ow/2\,0\,iw-ow)"#)
        #expect(y == #"clip(0.5*ih-oh/2\,0\,ih-oh)"#)
    }
}
