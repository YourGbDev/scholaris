import 'package:flutter/widgets.dart';

/// Org top-level tab content. Switches are instant on purpose: tab changes are
/// high-frequency navigation in an operational dashboard, so no cross-fade or
/// stacked outgoing view is used.
class OrgWorkspaceTransition extends StatelessWidget {
  const OrgWorkspaceTransition({
    super.key,
    required this.activeKey,
    required this.child,
  });
  final ValueKey<Object> activeKey;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return KeyedSubtree(
      key: activeKey,
      child: child,
    );
  }
}
