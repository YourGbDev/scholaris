import 'package:web/web.dart' as web;

/// Keeps `?data=` in the address bar so a reload restores the same state.
void writeDataParam(String value) {
  final uri = Uri.parse(web.window.location.href);
  final query = {...uri.queryParameters, 'data': value};
  web.window.history.replaceState(
    null,
    '',
    uri.replace(queryParameters: query).toString(),
  );
}
