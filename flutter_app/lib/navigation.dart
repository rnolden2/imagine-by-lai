import 'package:flutter/widgets.dart';

/// Route-name prefix for screens that need unlocked parent access.
///
/// When the app goes to the background the parent lock engages and every
/// parent route (and anything pushed above it, such as editors or dialogs)
/// is popped. Child activities and offline games keep their place.
const parentRoutePrefix = 'parent/';

RouteSettings parentRoute(String name) =>
    RouteSettings(name: '$parentRoutePrefix$name');

bool isParentRoute(Route<dynamic> route) =>
    route.settings.name?.startsWith(parentRoutePrefix) ?? false;

/// Mirrors the navigator's stack so the app can unwind a specific slice of it.
class RouteStackObserver extends NavigatorObserver {
  final List<Route<dynamic>> _routes = [];
  List<Route<dynamic>> get routes => List.unmodifiable(_routes);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.add(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.remove(route);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.remove(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index < 0) {
      if (newRoute != null) _routes.add(newRoute);
    } else if (newRoute == null) {
      _routes.removeAt(index);
    } else {
      _routes[index] = newRoute;
    }
  }

  /// Pops everything from the lowest parent route upwards, if any is open.
  void popParentRoutes(NavigatorState? navigator) {
    final first = _routes.indexWhere(isParentRoute);
    if (first < 0 || navigator == null) return;
    final keep = _routes.take(first).toSet();
    navigator.popUntil((route) => keep.contains(route));
  }
}
