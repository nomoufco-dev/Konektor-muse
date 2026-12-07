import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const KonektorApp());

// ---------------------------------------------------------------------------
// Gateway client — talks to a Muse Gateway (lynbyte/muse-gateway) over its
// local API: GET/PATCH /api/pool, POST /api/sessions, GET /api/health.
// ---------------------------------------------------------------------------
class Gateway {
  Gateway(this.baseUrl);
  String baseUrl; // no trailing slash

  Uri _u(String path) => Uri.parse('$baseUrl$path');

  Future<Map<String, dynamic>> pool() async {
    final r = await http
        .get(_u('/api/pool'))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  Future<bool> healthy() async {
    try {
      final r = await http
          .get(_u('/api/health'))
          .timeout(const Duration(seconds: 8));
      return r.statusCode == 200 &&
          (jsonDecode(r.body) as Map<String, dynamic>)['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> addSession(String name, String cookies) async {
    final r = await http
        .post(
          _u('/api/sessions'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            if (name.trim().isNotEmpty) 'name': name.trim(),
            'cookies': cookies,
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) {
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      throw Exception(j['error'] ?? 'HTTP ${r.statusCode}');
    }
  }

  Future<void> setStrategy(String strategy) async {
    await http.patch(
      _u('/api/pool'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'strategy': strategy}),
    );
  }

  Future<void> setEnabled(String accountId, bool enabled) async {
    await http.patch(
      _u('/api/pool'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'accountId': accountId, 'enabled': enabled}),
    );
  }
}

class Account {
  Account.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = (j['name'] as String?) ?? j['id'] as String,
        enabled = j['enabled'] == true,
        requests = (j['requests'] as num?)?.toInt(),
        cooldownUntil = (j['cooldownUntil'] as num?)?.toInt();

  final String id;
  final String name;
  final bool enabled;
  final int? requests;
  final int? cooldownUntil;

  bool get cooling =>
      cooldownUntil != null &&
      cooldownUntil! > DateTime.now().millisecondsSinceEpoch;
}

// ---------------------------------------------------------------------------
class KonektorApp extends StatelessWidget {
  const KonektorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ruang Konektor Akun',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFFE5484D),
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Gateway _gw = Gateway('https://gateway.kirashermes.my.id');
  String _strategy = 'round-robin';
  List<Account> _accounts = [];
  bool _loading = true;
  bool? _healthy;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('gateway_url');
    if (saved != null && saved.isNotEmpty) _gw = Gateway(saved);
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _healthy = await _gw.healthy();
      final p = await _gw.pool();
      _strategy = (p['strategy'] as String?) ?? 'round-robin';
      _accounts = ((p['accounts'] as List?) ?? [])
          .map((e) => Account.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _error =
          'Tidak bisa menjangkau gateway di ${_gw.baseUrl}.\n'
          'Pastikan alamatnya benar (ikon gerigi di atas) dan gateway-nya hidup.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _settings() async {
    final ctl = TextEditingController(text: _gw.baseUrl);
    final url = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Alamat gateway'),
        content: TextField(
          controller: ctl,
          decoration: const InputDecoration(
            hintText: 'https://gateway.kirashermes.my.id',
            helperText:
                'Tanpa garis miring di akhir. Boleh juga alamat lokal, '
                'mis. http://192.168.1.10:1412',
          ),
          keyboardType: TextInputType.url,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, ctl.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (url == null || url.isEmpty) return;
    final clean = url.replaceAll(RegExp(r'/+$'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gateway_url', clean);
    setState(() => _gw = Gateway(clean));
    await _load();
  }

  Future<void> _connect(Map<String, String> result) async {
    try {
      await _gw.addSession(result['name'] ?? '', result['cookies'] ?? '');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Akun terhubung dan masuk pool.')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal menghubungkan: $e')));
    }
  }

  Future<void> _loginFlow() async {
    final result = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
    );
    if (result != null) await _connect(result);
  }

  Future<void> _pasteFlow() async {
    final nameCtl = TextEditingController();
    final cookieCtl = TextEditingController();
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tempel cookie sesi'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtl,
                decoration: const InputDecoration(
                  labelText: 'Nama akun (bebas)',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: cookieCtl,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Cookie (wajib ada hatch_sess)',
                  hintText: 'hatch_sess=…; hatch_gw=…; datr=…',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, {
              'name': nameCtl.text,
              'cookies': cookieCtl.text.trim(),
            }),
            child: const Text('Hubungkan'),
          ),
        ],
      ),
    );
    if (result == null) return;
    if (!(result['cookies'] ?? '').contains('hatch_sess=')) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cookie harus memuat hatch_sess.')),
      );
      return;
    }
    await _connect(result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ruang Konektor Akun'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Alamat gateway',
            onPressed: _settings,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Muat ulang',
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _load,
                      child: const Text('Coba lagi'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.circle,
                        size: 10,
                        color: _healthy == true ? Colors.green : Colors.red,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _healthy == true
                              ? 'Gateway sehat — ${_gw.baseUrl}'
                              : 'Gateway tidak menjawab — ${_gw.baseUrl}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Strategi pool',
                      border: OutlineInputBorder(),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _strategy,
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(
                            value: 'round-robin',
                            child: Text('Round-robin (bergantian)'),
                          ),
                          DropdownMenuItem(
                            value: 'fallback',
                            child: Text('Fallback (cadangan)'),
                          ),
                          DropdownMenuItem(
                            value: 'fusion',
                            child: Text('Fusion (gabungan)'),
                          ),
                        ],
                        onChanged: (v) async {
                          if (v == null) return;
                          setState(() => _strategy = v);
                          await _gw.setStrategy(v);
                          await _load();
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${_accounts.length} akun terhubung',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  if (_accounts.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Belum ada akun. Tekan tombol di bawah untuk '
                          'menghubungkan akun pertamamu — cukup dengan login.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  for (final a in _accounts)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          a.cooling
                              ? Icons.hourglass_top
                              : a.enabled
                              ? Icons.check_circle
                              : Icons.pause_circle,
                          color: a.cooling
                              ? Colors.orange
                              : a.enabled
                              ? Colors.green
                              : Colors.grey,
                        ),
                        title: Text(a.name),
                        subtitle: Text(
                          a.cooling
                              ? 'Istirahat (cooldown)'
                              : a.enabled
                              ? 'Siap${a.requests != null ? ' — ${a.requests} request' : ''}'
                              : 'Nonaktif',
                        ),
                        trailing: Switch(
                          value: a.enabled,
                          onChanged: (v) async {
                            await _gw.setEnabled(a.id, v);
                            await _load();
                          },
                        ),
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _loginFlow,
                    icon: const Icon(Icons.login),
                    label: const Text('Login & Hubungkan Akun'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _pasteFlow,
                    icon: const Icon(Icons.content_paste),
                    label: const Text('Tempel Cookie (cara manual)'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Cara login: aplikasi membuka muse.ai, kamu login seperti '
                    'biasa, lalu aplikasi mengambil cookie sesinya dan '
                    'menghubungkannya ke gateway. Cookie hanya dikirim ke '
                    'alamat gateway yang kamu atur sendiri.',
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Login page: muse.ai inside a WebView. Once hatch_sess exists in the cookie
// jar, the session can be captured and sent to the gateway — pure login, no
// manual cookie copying.
// ---------------------------------------------------------------------------
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _nameCtl = TextEditingController();
  bool _sessionSeen = false;
  bool _busy = false;

  Future<Map<String, String>> _readCookies() async {
    final cookies = await CookieManager.instance().getCookies(
      url: WebUri('https://muse.ai'),
    );
    final map = <String, String>{};
    for (final c in cookies) {
      final v = c.value.toString();
      if (c.name.isNotEmpty && v.isNotEmpty) map[c.name] = v;
    }
    return map;
  }

  Future<void> _check() async {
    final map = await _readCookies();
    if (mounted && map.containsKey('hatch_sess')) {
      setState(() => _sessionSeen = true);
    }
  }

  Future<void> _capture() async {
    setState(() => _busy = true);
    final map = await _readCookies();
    if (!map.containsKey('hatch_sess')) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sesi login belum ditemukan. Selesaikan login dulu, lalu coba lagi.',
            ),
          ),
        );
        setState(() => _busy = false);
      }
      return;
    }
    final cookieStr = map.entries.map((e) => '${e.key}=${e.value}').join('; ');
    if (mounted) {
      Navigator.pop(context, {'name': _nameCtl.text, 'cookies': cookieStr});
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Login Muse')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _nameCtl,
              decoration: const InputDecoration(
                labelText: 'Nama akun (bebas, mis. Akun utama)',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          if (_sessionSeen)
            Container(
              width: double.infinity,
              color: Colors.green.withValues(alpha: 0.15),
              padding: const EdgeInsets.all(10),
              child: const Text(
                'Sesi login terdeteksi — tekan tombol di bawah untuk menghubungkan.',
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri('https://muse.ai/')),
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                thirdPartyCookiesEnabled: true,
                sharedCookiesEnabled: true,
              ),
              onLoadStop: (controller, url) => _check(),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _capture,
                  icon: const Icon(Icons.link),
                  label: Text(_busy ? 'Mengambil sesi…' : 'Ambil Sesi & Hubungkan'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
