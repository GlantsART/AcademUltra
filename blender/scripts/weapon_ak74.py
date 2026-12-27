"""Winter-district viewmodel: a solid, stylized AK silhouette."""

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common_weapons as w


def cheek_marks(points, half_width, mat):
    """Raised colour facets, visible from either side of the viewmodel."""
    for side in (-1, 1):
        w.profile(points, .0016, mat, x=side * half_width)


def build():
    w.begin()

    # Large fields of warm lacquer and a contrasting charcoal heel.
    w.profile([(-.335, .084), (-.298, .091), (-.105, .091), (-.053, .078),
               (-.051, .046), (-.132, .031), (-.212, -.009), (-.330, -.038)],
              .047, 'wood', bevel=.005)
    w.profile([(-.348, .081), (-.331, .086), (-.326, -.038), (-.343, -.041)],
              .051, 'rubber', bevel=.003)
    cheek_marks([(-.315, .055), (-.263, .068), (-.164, .069), (-.238, .059)],
                .0236, 'grain')
    cheek_marks([(-.305, .020), (-.271, .033), (-.216, .039), (-.259, .028)],
                .0236, 'grain')

    receiver = w.profile([(-.066, .100), (.171, .100), (.184, .084), (.164, .043),
               (.099, .035), (-.054, .038)], .052, 'steel', bevel=.003)
    w.pocket(receiver, .067, .143, .0, .078, .038)   # the magazine well
    w.rod((0, -.061, .097), (0, .168, .097), .026, 'edge', n=8)
    w.profile([(.120,.117),(.168,.112),(.165,.126),(.122,.133)],.022,'dark',bevel=.001)
    w.profile([(-.009, .047), (.034, .040), (.003, -.060), (-.034, -.054)],
              .040, 'bakelite', bevel=.004)

    w.profile([(.166, .093), (.361, .090), (.354, .053), (.307, .039),
               (.212, .037), (.169, .049)], .058, 'wood', bevel=.005)
    w.rod((0, .168, .100), (0, .357, .100), .021, 'grain', n=8)
    cheek_marks([(.183, .069), (.225, .077), (.330, .073), (.269, .066)],
                .0292, 'grain')
    w.box((0, .356, .079), (.058, .016, .061), 'steel', bevel=.003)

    # Closed graphic masses only; the tip is a flat painted end cap.
    w.rod((0, .352, .084), (0, .548, .084), .013, 'steel')
    w.profile([(.352, .110), (.384, .108), (.411, .090), (.381, .085),
               (.354, .093)], .025, 'edge')
    w.profile([(.495, .086), (.515, .086), (.512, .143), (.502, .143)],
              .019, 'steel', bevel=.001)
    w.box((0, .507, .144), (.027, .014, .008), 'edge')
    w.rod((0, .537, .084), (0, .586, .084), .018, 'edge')
    for side in (-1, 1):
        w.profile([(.558,.090),(.570,.090),(.572,.080),(.560,.078)],
                  .002, 'dark', x=side*.017)
        w.profile([(-.045,.080),(.075,.077),(.085,.069),(-.038,.073)],
                  .0016, 'dark', x=side*.026)
    w.rod((0, .586, .084), (0, .592, .084), .018, 'dark')
    w.part('Body')

    # A single removable colour block with a swept, faceted contour.
    w.profile([(.069, .045), (.141, .045), (.146, -.013), (.160, -.063),
               (.191, -.120), (.211, -.147), (.155, -.175), (.124, -.138),
               (.095, -.084), (.076, -.032)], .036, 'bakelite', bevel=.003)
    cheek_marks([(.086, .017), (.093, .017), (.100, -.034), (.120, -.085),
                 (.148, -.136), (.124, -.103), (.098, -.054)], .0182, 'grain')
    w.profile([(.152, -.169), (.207, -.140), (.216, -.150), (.159, -.180)],
              .041, 'dark', bevel=.002)
    w.profile([(.074, .044), (.136, .044), (.136, .060), (.080, .056)], .026, 'dark')   # the feed lips
    w.part('Magazine', pivot=(0, .105, .041))
    # The top cartridge: seen when a fresh magazine comes up, gone from an empty one.
    w.rod((0, .080, .061), (0, .114, .063), .0062, 'brass', 8)
    w.rod((0, .114, .063), (0, .133, .064), .0040, 'grain', 8, .0012)
    w.part('Round', pivot=(0, .105, .041))

    w.hands((0, 0, 0), (0, .253, .060))
    w.finish('ak74', (0, .592, .084))


if __name__ == '__main__':
    build()
