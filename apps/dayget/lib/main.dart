import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'chat/dayget_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await createDayGetStorage();
  runApp(DayGetApp(storage: storage));
}
