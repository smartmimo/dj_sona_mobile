import 'package:material_ui/material_ui.dart';

import 'package:djsona_mobile/utils/responsive/responsive.dart';
import 'package:djsona_mobile/view/landing_page/desktop/desktop_landing_page.dart';
import 'package:djsona_mobile/view/landing_page/mobile/mobile_landing_page.dart';

/// Chooses between the phone shell and the wide-screen shell.
///
/// This is the page the router lands on, so it is the one place that has to
/// know both layouts exist. The decision is a single flag —
/// [ResponsiveMetrics.hasSideNavigation] — rather than a raw width comparison:
/// everything else about the two shells (card columns, paddings, bar heights)
/// is already encoded in [ResponsiveMetrics], so adding a fourth family means
/// adding one entry there and one branch here.
///
/// Reading the flag through [BuildContext] registers a dependency on
/// [ResponsiveScope], which the app mounts in `MaterialApp.builder`. Dragging
/// the browser window across the 1024px boundary therefore swaps the shells
/// without a reload. The swap does *not* carry the active tab across, though:
/// each shell builds its own [AutoTabsScaffold], and the index lives in that
/// [AutoTabsRouter]'s State, so crossing the boundary discards it and the new
/// shell opens on the home tab.
class LandingPage extends StatelessWidget {
  const LandingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return context.hasSideNavigation ? const DesktopLandingPage() : MobileLandingPage();
  }
}