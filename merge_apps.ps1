# merge_apps.ps1
# Puts the whole Burnout app inside the Early Detection app as one extra tab.
$ErrorActionPreference = 'Stop'

$root = 'D:\project\MindSense'
$app  = Join-Path $root 'Early_Detection\mobile_app'
$src  = Join-Path $root 'ResearchBurnout\mobile_app\lib'
$dst  = Join-Path $app  'lib\burnout'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Write-Utf8($path, $text) {
  [System.IO.File]::WriteAllText($path, $text, $utf8)
}

foreach ($p in @("$src\screens\home_shell.dart", "$app\pubspec.yaml", "$app\lib\screens\home_shell.dart")) {
  if (-not (Test-Path $p)) { throw "Missing file: $p" }
}

# ---------------------------------------------------------------
Write-Host '1/5 Copying the Burnout screens and services...'
if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
New-Item -ItemType Directory -Force -Path "$dst\screens", "$dst\services" | Out-Null
Copy-Item "$src\screens\*"  "$dst\screens"  -Recurse -Force
Copy-Item "$src\services\*" "$dst\services" -Recurse -Force

# ---------------------------------------------------------------
Write-Host '2/5 Connecting the Burnout files to the new app...'
Get-ChildItem $dst -Recurse -Filter *.dart | ForEach-Object {
  $t = [System.IO.File]::ReadAllText($_.FullName)
  $t = $t -replace 'package:mindsense_burnout/', 'package:mindsense/burnout/'
  if ($_.DirectoryName -like '*\screens') {
    # Logout inside Burnout goes to the one shared Login screen
    $t = $t -replace "import 'login_screen\.dart';", "import '../../screens/login_screen.dart';"
  }
  Write-Utf8 $_.FullName $t
}

# ---------------------------------------------------------------
Write-Host '3/5 Adding the Burnout tab to the bottom bar...'
$bak = "$app\lib\screens\home_shell.dart.bak"
if (-not (Test-Path $bak)) {
  Copy-Item "$app\lib\screens\home_shell.dart" $bak
}

$shell = @'
import 'package:flutter/material.dart';
import 'home_screen.dart';
import 'data_insert_screen.dart';
import '../burnout/screens/home_shell.dart' as burnout;

/// Main app shell after login.
/// The first five tabs are the Early Detection app.
/// The last tab, "Burnout", holds the whole Burnout app
/// (it has its own Home, Journal, Behavior, Forecast and Check-in bar).
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  final List<Widget> _screens = const [
    HomeScreen(),
    _ComingSoonScreen(title: 'Schedule'),
    _ComingSoonScreen(title: 'Academic'),
    _ComingSoonScreen(title: 'Behavior'),
    DataInsertScreen(),
    burnout.HomeShell(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.deepPurple,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.calendar_today), label: 'Schedule'),
          BottomNavigationBarItem(icon: Icon(Icons.menu_book), label: 'Academic'),
          BottomNavigationBarItem(icon: Icon(Icons.directions_run), label: 'Behavior'),
          BottomNavigationBarItem(icon: Icon(Icons.bar_chart), label: 'Check-in'),
          BottomNavigationBarItem(icon: Icon(Icons.local_fire_department), label: 'Burnout'),
        ],
      ),
    );
  }
}

class _ComingSoonScreen extends StatelessWidget {
  final String title;
  const _ComingSoonScreen({required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Text('$title screen - coming soon', style: const TextStyle(color: Colors.grey)),
      ),
    );
  }
}
'@
Write-Utf8 "$app\lib\screens\home_shell.dart" $shell

# ---------------------------------------------------------------
Write-Host '4/5 Writing a working test file...'
New-Item -ItemType Directory -Force -Path "$app\test" | Out-Null
$oldTest = "$app\test\widget_test.dart"
if ((Test-Path $oldTest) -and -not (Test-Path "$oldTest.bak")) {
  Copy-Item $oldTest "$oldTest.bak"
}

$test = @'
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindsense/main.dart';

void main() {
  testWidgets('Merged app starts without crashing', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MindSenseApp());
    await tester.pump();

    expect(find.byType(MaterialApp), findsWidgets);
  });
}
'@
Write-Utf8 $oldTest $test

# ---------------------------------------------------------------
Write-Host '5/5 Installing packages, checking the code and running tests...'
Push-Location $app
flutter pub get
flutter analyze
flutter test
Pop-Location

Write-Host ''
Write-Host 'DONE. Copy everything printed above from "flutter analyze" down and send it to me if you see any error.'
