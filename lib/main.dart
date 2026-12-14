import 'dart:async';
import 'obd_v08.dart' as v08;
import 'ford_uds.dart' as uds;
import 'incrementos.dart' as inc;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const FordApp());

class ObdService {
  static const _channel = MethodChannel('ford_diagnostic/obd');
  Future<List<Map<String, String>>> paired() async {
    final result = await _channel.invokeMethod<List<dynamic>>('paired');
    return (result ?? []).map((e) => Map<String, String>.from(e as Map)).toList();
  }
  Future<void> connect(String address) => _channel.invokeMethod('connect', {'address': address});
  Future<void> disconnect() => _channel.invokeMethod('disconnect');
  Future<String> command(String cmd) async =>
      (await _channel.invokeMethod<String>('command', {'command': cmd})
          .timeout(const Duration(seconds: 12))) ?? '';
  Future<String> enterExtendedSession() async {
    final raw = await command('1003');
    final bytes = v08.elmPayloadBytes(raw);
    if (bytes.length < 2 || bytes[0] != 0x50 || bytes[1] != 0x03) {
      throw StateError('Modulo nao confirmou sessao estendida: ${raw.trim()}');
    }
    return raw;
  }

  Future<String> restoreDefaultSession() async {
    final raw = await command('1001');
    final bytes = v08.elmPayloadBytes(raw);
    if (bytes.length < 2 || bytes[0] != 0x50 || bytes[1] != 0x01) {
      throw StateError('Modulo nao confirmou sessao padrao: ${raw.trim()}');
    }
    return raw;
  }

  /// Configura enderecamento fisico e filtro de resposta para um modulo.
  /// Nao continua se o ELM327 nao confirmar os dois comandos AT.
  Future<void> configureCanTarget(String txId, String rxId) async {
    for (final cmd in ['AT SH $txId', 'AT CRA $rxId']) {
      final response = (await command(cmd)).trim().toUpperCase();
      if (!response.contains('OK') || response.contains('ERROR') ||
          response.contains('?')) {
        throw StateError('ELM327 nao confirmou $cmd: $response');
      }
    }
  }

  /// Retorna ao filtro automatico e ao endereco funcional OBD-II.
  Future<void> restoreCanAddressing() async {
    for (final cmd in ['AT AR', 'AT SH 7DF']) {
      final response = (await command(cmd)).trim().toUpperCase();
      if (!response.contains('OK') || response.contains('ERROR') ||
          response.contains('?')) {
        throw StateError('ELM327 nao confirmou $cmd: $response');
      }
    }
  }

  Future<void> initialize() async {
    for (final cmd in ['ATZ', 'ATE0', 'ATL0', 'ATS0', 'ATH0', 'ATSP0']) {
      final response = (await command(cmd)).toUpperCase();
      if (response.contains('?') || response.contains('ERROR')) {
        throw StateError('ELM327 rejeitou $cmd: $response');
      }
    }
    final response = (await command('0100')).toUpperCase();
    if (!response.contains('41')) {
      throw StateError('ELM327 respondeu, mas o veículo não retornou dados OBD-II: $response');
    }
  }
}

String? obdData(String response, String service, String pid) {
  final cleaned = response.toUpperCase().split(RegExp(r'[\r\n]')).where((line) => !line.contains('SEARCHING') && !line.contains('NO DATA') && !line.contains('STOPPED') && !line.contains('ERROR')).join().replaceAll(RegExp(r'[^0-9A-F]'), '');
  final marker = '$service$pid';
  final i = cleaned.indexOf(marker);
  if (i < 0) return null;
  return cleaned.substring(i + marker.length);
}

int? byteAt(String data, int offset) {
  if (data.length < offset + 2) return null;
  return int.tryParse(data.substring(offset, offset + 2), radix: 16);
}

/// Valor numerico do PID (null = indisponivel). Formatacao fica na tela.
double? decodePidValue(String pid, String response) {
  final d = obdData(response, '41', pid);
  if (d == null) return null;
  final a = byteAt(d, 0);
  final b = byteAt(d, 2);
  if (a == null) return null;
  switch (pid) {
    case '05': return (a - 40).toDouble();
    case '0C': return b == null ? null : (a * 256 + b) / 4;
    case '0D': return a.toDouble();
    case '0F': return (a - 40).toDouble();
    case '04': return a * 100 / 255;
    case '42': return b == null ? null : (a * 256 + b) / 1000;
    case '11': return a * 100 / 255;
    case '0E': return a / 2 - 64;
    case '0B': return a.toDouble();
    case '46': return (a - 40).toDouble();
    default: return null;
  }
}

String formatPid(String pid, double? value) {
  if (value == null) return '—';
  switch (pid) {
    case '05': return '${value.round()} °C';
    case '0C': return '${value.round()} rpm';
    case '0D': return '${value.round()} km/h';
    case '0F': return '${value.round()} °C';
    case '04': return '${value.toStringAsFixed(1)} %';
    case '42': return '${value.toStringAsFixed(2)} V';
    case '11': return '${value.toStringAsFixed(1)} %';
    case '0E': return '${value.toStringAsFixed(1)}°';
    case '0B': return '${value.round()} kPa';
    case '46': return '${value.round()} °C';
    default: return value.toStringAsFixed(1);
  }
}

/// Inventário de módulos: catálogo de funções, NÃO uma alegação de acesso real.
/// A descoberta Ford específica requer implementação e validação de CAN/ISO-TP.
class FordModuleCapability {
  final String id, name, bus, notes;
  final bool activeTestsAllowed;
  const FordModuleCapability(this.id, this.name, this.bus, this.notes,
      {this.activeTestsAllowed = false});
}

const fordModules = <FordModuleCapability>[
  FordModuleCapability('PCM', 'Motor e injeção', 'HS-CAN', 'OBD2 genérico disponível; funções Ford aprimoradas pendentes'),
  FordModuleCapability('TCM', 'Transmissão PowerShift DPS6', 'HS-CAN', 'DTCs, temperaturas, atuadores e adaptações exigem protocolo validado'),
  FordModuleCapability('ABS', 'Freios e estabilidade', 'HS-CAN', 'Leitura de falhas aprimorada ainda não implementada'),
  FordModuleCapability('PSCM', 'Direção elétrica', 'HS-CAN', 'Acesso aprimorado ainda não implementado'),
  FordModuleCapability('BCM', 'Módulo de carroceria', 'MS-CAN/varia', 'Pode exigir hardware com comutação HS/MS-CAN'),
  FordModuleCapability('IPC', 'Painel de instrumentos', 'MS-CAN/varia', 'Disponibilidade depende da arquitetura do veículo'),
  FordModuleCapability('RCM', 'Airbag e retenção', 'HS-CAN/varia', 'Nenhum teste ativo permitido'),
];

class FordApp extends StatelessWidget {
  const FordApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Ford Diagnostic Pro', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark,
      colorSchemeSeed: const Color(0xFF4BA3FF), scaffoldBackgroundColor: const Color(0xFF101A2A)),
    home: const Dashboard(),
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final obd = ObdService();
  List<Map<String, String>> devices = [];
  final values = <String, double?>{};
  final history = <String>[];
  final supported = <String>{};
  String adapterInfo = 'Não identificado';
  String protocolInfo = 'Não identificado';
  String vin = 'Não consultado';
  String configReport = '';
  String crankResult = '';
  bool crankTesting = false;
  String selfTestReport = '';
  String didMonitorResult = '';
  v08.ReadinessInfo? readiness;
  final Map<String, String> freezeFrame = {};
  final Map<String, List<uds.ModuleDtc>> moduleDtcs = {};
  final Map<String, String> moduleReadErrors = {};
  final Set<String> modulesResponded = {};
  bool readingModules = false;
  String moduleProgress = '';
  final TextEditingController didController = TextEditingController();
  String didModuleId = 'TCM';
  String didResult = '';
  inc.DriveMode driveMode = inc.DriveMode.normal;
  final Set<String> shownAlerts = {};
  int oilLastChangeKm = 0;
  int oilIntervalKm = 10000;
  int odometerKm = 0;
  final TextEditingController odometerController = TextEditingController();
  final TextEditingController oilIntervalController =
      TextEditingController(text: '10000');
  final TextEditingController gasPriceController = TextEditingController();
  final TextEditingController ethanolPriceController =
      TextEditingController();
  final TextEditingController gasKmLController =
      TextEditingController(text: '11');
  final TextEditingController ethanolKmLController =
      TextEditingController(text: '7.7');
  String flexResult = '';
  bool showGauges = true;
  bool showGear = true;
  bool showHealth = true;
  bool showTrip = true;
  int accentIndex = 0;
  static const dashboardBlocks = <String, String>{
    'gauges': 'Medidores RPM e velocímetro',
    'gear': 'Marcador de marcha e modos',
    'health': 'Saúde do carro',
    'overview': 'Cartão do veículo',
    'shortcuts': 'Atalhos rápidos',
    'trip': 'Estatísticas de viagem',
    'artwork': 'Imagem do veículo',
  };
  List<String> dashboardOrder = dashboardBlocks.keys.toList();
  List<String> draftOrder = dashboardBlocks.keys.toList();
  static const accentColors = <Color>[
    Color(0xFF42CFFF), Color(0xFF3AE3A4), Color(0xFFFFB020),
    Color(0xFFE5484D), Color(0xFFB388FF), Color(0xFFFFFFFF),
  ];
  Color get accentColor => accentColors[accentIndex.clamp(0, 5)];
  bool discovering = false;
  final sessionReadings = <String>[];
  Map<String, double?> lastGoodValues = {};
  final List<double> speedSamples = [];
  final List<double> temperatureSamples = [];
  final List<double> rpmSamples = [];
  final List<double> voltageSamples = [];
  final Map<String, String> moduleInfo = {};
  final List<String> didScanResults = [];
  String didScanProgress = '';
  bool recordingLive = false;
  String canNetwork = 'HS';
  String adapterKind = 'Adaptador nao identificado';
  List<uds.FordModuleTarget> get activeModules =>
      canNetwork == 'MS' ? uds.msCanModules : uds.hsCanModules;
  final List<String> liveRecording = [];
  final Map<String, double> sensorMin = {};
  final Map<String, double> sensorMax = {};
  DateTime? lastTripSample;
  double tripKm = 0;
  double estimatedLiters = 0;
  double? fuelPercent;
  double? currentLph;
  double? currentKml;
  v08.FuelType fuelType = v08.FuelType.gasoline;
  List<String> codes = [];
  final List<v08.DiagnosticCode> allCodes = [];
  int selectedTab = 0;
  bool editingPanel = false;
  bool showVehicleBanner = true;
  bool compactSensors = false;
  final List<String> sensorOrder = ['05', '0C', '42', '0D', '0F', '04', '11', '0E', '0B', '46'];
  final Set<String> hiddenSensors = <String>{};
  bool connected = false, busy = false;
  String? lastAddress;
  int reconnectAttempts = 0;
  bool reconnecting = false;
  bool connectingBluetooth = false;
  bool readingDiagnosticCodes = false;
  String diagnosticProgress = '';
  String status = 'Desconectado';
  Timer? timer;
  final pids = const {'05':'Temperatura motor', '0C':'Rotação', '0D':'Velocidade',
    '42':'Tensão módulo', '0F':'Temperatura admissão', '04':'Carga calculada',
    '11':'Acelerador', '0E':'Avanço ignição', '0B':'Pressão admissão',
    '46':'Temperatura ambiente'};

  @override
  void initState() {
    super.initState();
    loadHistory();
    loadPanelPreferences();
    loadLayoutPreferences();
    loadTrip();
  }

  Future<void> loadLayoutPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      showVehicleBanner = prefs.getBool('show_vehicle_banner_v07') ?? true;
      compactSensors = prefs.getBool('compact_sensors_v07') ?? false;
      driveMode = inc.DriveMode.values[
          (prefs.getInt('drive_mode') ?? 1).clamp(0, 2)];
      oilLastChangeKm = prefs.getInt('oil_last_change_km') ?? 0;
      oilIntervalKm = prefs.getInt('oil_interval_km') ?? 10000;
      odometerKm = prefs.getInt('odometer_km') ?? 0;
      odometerController.text = odometerKm == 0 ? '' : '$odometerKm';
      oilIntervalController.text = '$oilIntervalKm';
      showGauges = prefs.getBool('show_gauges') ?? true;
      showGear = prefs.getBool('show_gear') ?? true;
      showHealth = prefs.getBool('show_health') ?? true;
      showTrip = prefs.getBool('show_trip') ?? true;
      accentIndex = (prefs.getInt('accent_index') ?? 0).clamp(0, 5);
      final savedOrder = prefs.getStringList('dashboard_order') ?? [];
      dashboardOrder = [
        for (final id in savedOrder)
          if (dashboardBlocks.containsKey(id)) id,
        for (final id in dashboardBlocks.keys)
          if (!savedOrder.contains(id)) id,
      ];
      draftOrder = [...dashboardOrder];
    });
  }

  Future<void> updateLayout({bool? banner, bool? compact}) async {
    setState(() {
      if (banner != null) showVehicleBanner = banner;
      if (compact != null) compactSensors = compact;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('show_vehicle_banner_v07', showVehicleBanner);
    await prefs.setBool('compact_sensors_v07', compactSensors);
  }

  Future<void> loadPanelPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('panel_sensor_order_v06') ?? [];
    final known = sensorOrder.toSet();
    final ordered = <String>[
      ...saved.where(known.contains).toSet(),
      ...sensorOrder.where((pid) => !saved.contains(pid)),
    ];
    final hidden = (prefs.getStringList('panel_hidden_sensors_v06') ?? [])
        .where(known.contains).toSet();
    if (!mounted) return;
    setState(() {
      sensorOrder..clear()..addAll(ordered);
      hiddenSensors..clear()..addAll(hidden);
    });
  }

  Future<void> savePanelPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('panel_sensor_order_v06', sensorOrder);
    await prefs.setStringList('panel_hidden_sensors_v06', hiddenSensors.toList());
  }

  void moveSensor(int oldIndex, int newIndex) {
    setState(() {
      
      final item = sensorOrder.removeAt(oldIndex);
      sensorOrder.insert(newIndex, item);
    });
    savePanelPreferences();
  }

  void resetPanel() {
    setState(() {
      sensorOrder..clear()..addAll(['05', '0C', '42', '0D', '0F', '04', '11', '0E', '0B', '46']);
      hiddenSensors.clear();
    });
    savePanelPreferences();
  }

  Future<void> loadTrip() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      tripKm = prefs.getDouble('trip_km_v08') ?? 0;
      estimatedLiters = prefs.getDouble('trip_liters_v08') ?? 0;
    });
  }

  Future<void> saveTrip() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('trip_km_v08', tripKm);
    await prefs.setDouble('trip_liters_v08', estimatedLiters);
  }

  Future<void> resetTrip() async {
    setState(() {
      tripKm = 0;
      estimatedLiters = 0;
      speedSamples.clear();
      temperatureSamples.clear();
      lastTripSample = null;
    });
    await saveTrip();
  }

  Future<void> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => history.addAll(prefs.getStringList('diagnostic_history') ?? []));
  }

  Future<void> record(String event) async {
    final entry = '${DateTime.now().toIso8601String()} | $event';
    history.insert(0, entry);
    if (history.length > 1000) history.removeRange(1000, history.length);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('diagnostic_history', history);
    if (mounted) setState(() {});
  }

  Future<void> discover() async {
    if (!connected || polling || discovering) return;
    setState(() => discovering = true);
    try {
      adapterInfo = (await obd.command('ATI')).trim();
      protocolInfo = (await obd.command('ATDP')).trim();
      supported.clear();
      for (final base in [0, 32, 64, 96, 128, 160, 192, 224]) {
        final pid = base.toRadixString(16).padLeft(2, '0').toUpperCase();
        final data = obdData(await obd.command('01$pid'), '41', pid);
        if (data == null || data.length < 8) break;
        final mask = int.tryParse(data.substring(0, 8), radix: 16);
        if (mask == null) break;
        for (var i = 0; i < 32; i++) {
          if ((mask & (1 << (31 - i))) != 0) supported.add((base + i + 1).toRadixString(16).padLeft(2, '0').toUpperCase());
        }
        if ((mask & 1) == 0) break;
      }
      readiness = v08.parseReadiness(await obd.command('0101'));
      // Identifica o adaptador pela rede que responde: HS-CAN e o ELM327
      // comum ou a chave em HS; MS-CAN so responde com chave HS/MS em MS.
      Future<bool> probeNet(uds.FordModuleTarget m) async {
        // Falha ao configurar AT SH/CRA e problema do adaptador: nao
        // classificar como ECU ausente nem continuar para outra rede.
        try {
          await obd.configureCanTarget(m.txId, m.rxId);
        } catch (e) {
          try { await obd.restoreCanAddressing(); } catch (_) {}
          rethrow;
        }
        try {
          await obd.enterExtendedSession();
          final raw = await obd.command('1902FF');
          await record('Sonda ${m.id} | bruto: ${raw.trim()}');
          return uds.udsModuleResponded(raw);
        } catch (e) {
          await record('Sonda ${m.id}: ECU sem resposta valida: $e');
          return false;
        } finally {
          try { await obd.restoreDefaultSession(); } catch (_) {}
          try { await obd.restoreCanAddressing(); } catch (_) {}
        }
      }
      // Uma ECU sem resposta nao deve descartar a rede inteira.
      String? hsModule;
      for (final module in [uds.hsCanModules[0], uds.hsCanModules[1]]) {
        if (await probeNet(module)) { hsModule = module.id; break; }
      }
      String? msModule;
      if (hsModule == null) {
        for (final module in [uds.msCanModules[0], uds.msCanModules[1]]) {
          if (await probeNet(module)) { msModule = module.id; break; }
        }
      }
      if (mounted) {
        setState(() {
          if (hsModule != null) {
            canNetwork = 'HS';
            didModuleId = hsModule;
            adapterKind = 'ELM327 comum ou chave em HS-CAN';
            status = 'Conectado: rede HS-CAN (motor e cambio)';
          } else if (msModule != null) {
            canNetwork = 'MS';
            didModuleId = msModule;
            adapterKind = 'Adaptador com chave HS/MS em MS-CAN';
            status = 'Conectado: rede MS-CAN (painel e carroceria)';
          } else {
            adapterKind = 'Adaptador conectado, rede nao identificada';
          }
        });
      }
      await record('Descoberta: ${supported.length} PIDs anunciados; adaptador $adapterInfo; protocolo $protocolInfo; tipo: $adapterKind');
    } catch (e) { report(e); }
    finally { if (mounted) setState(() => discovering = false); }
  }

  /// Leitura completa de configuracao (somente leitura): adaptador,
  /// protocolo, PIDs suportados, prontidao, VIN e identificacao dos
  /// modulos da rede selecionada. Gera um relatorio copiavel.
  Future<void> readAllConfig() async {
    if (!connected || busy || discovering) return;
    await pausePolling();
    try {
      await discover();
      await readVin();
      await readModuleInfo();
      final lines = <String>[
        'Adaptador: $adapterInfo',
        'Tipo: $adapterKind',
        'Protocolo: $protocolInfo',
        'Rede: ${canNetwork == 'HS' ? 'HS-CAN' : 'MS-CAN'}',
        'PIDs suportados (${supported.length}): ${supported.join(' ')}',
        if (readiness != null)
          'Luz de injecao: ${readiness!.milOn ? 'acesa' : 'apagada'}; DTCs: ${readiness!.dtcCount}; monitores ${readiness!.monitorsReady}/${readiness!.monitorsTotal}',
        'VIN: $vin',
        ...moduleInfo.entries.map((e) => '${e.key}: ${e.value}'),
      ];
      if (mounted) setState(() {
        configReport = lines.join('\n');
        status = 'Leitura completa de configuracao concluida';
      });
      await record('Configuracao:\n$configReport');
    } catch (e) { report(e); }
    finally { resumePolling(); }
  }

  /// Teste de partida (somente leitura): mede a menor tensao enquanto
  /// o motor de arranque gira. Abaixo de 9,6 V indica bateria fraca,
  /// cabo/terminal com mau contato ou arranque pesado.
  Future<void> crankTest() async {
    if (!connected || busy || discovering || crankTesting) return;
    setState(() { crankTesting = true; crankResult = 'Ligue o motor agora...'; });
    await pausePolling();
    double? minVoltage;
    var started = false;
    try {
      for (var i = 0; i < 60; i++) {
        final v = decodePidValue('42', await obd.command('0142'));
        final rpm = decodePidValue('0C', await obd.command('010C'));
        if (v != null && (rpm == null || rpm < 400)) {
          if (minVoltage == null || v < minVoltage) minVoltage = v;
        }
        if (rpm != null && rpm > 400) { started = true; break; }
      }
      final result = !started
          ? 'Motor nao ligou durante o teste. Tente de novo e ligue quando pedir.'
          : minVoltage == null
              ? 'Nao foi possivel medir a tensao na partida.'
              : minVoltage >= 9.6
                  ? 'Partida boa: menor tensao ${minVoltage.toStringAsFixed(1)} V.'
                  : minVoltage >= 9.0
                      ? 'Partida fraca: menor tensao ${minVoltage.toStringAsFixed(1)} V. Bateria ou cabos merecem teste.'
                      : 'Partida muito fraca: menor tensao ${minVoltage.toStringAsFixed(1)} V. Bateria, terminal ou motor de arranque.';
      if (mounted) setState(() => crankResult = result);
      await record('Teste de partida: $result');
    } catch (e) { report(e); }
    finally {
      if (mounted) setState(() => crankTesting = false);
      resumePolling();
    }
  }

  /// Autoteste seguro dos modulos: presenca, falhas e identificacao,
  /// tudo somente leitura. Nao aciona atuadores.
  Future<void> moduleSelfTest() async {
    if (!connected || busy || discovering) return;
    await readModuleDtcs();
    await readModuleInfo();
    final lines = <String>[];
    for (final module in activeModules) {
      final ok = modulesResponded.contains(module.id);
      final faults = moduleDtcs[module.id]?.length ?? 0;
      final readError = moduleReadErrors[module.id];
      lines.add('${module.id} ${module.name}: '
          '${!ok ? 'sem resposta' : readError != null ? 'respondeu, mas $readError' : 'respondeu, $faults falha(s)'}');
    }
    if (mounted) setState(() {
      selfTestReport = lines.join('\n');
      status = 'Autoteste dos modulos concluido';
    });
    await record('Autoteste modulos:\n$selfTestReport');
  }

  Future<void> readVin() async {
    if (!connected || polling || busy || discovering) return;
    setState(() => busy = true);
    try {
      final raw = await obd.command('0902');
      // VIN pode chegar fragmentado em quadros ISO-TP: remontar e decodificar.
      vin = v08.decodeVin(raw) ?? 'VIN indisponível (resposta inválida ou incompleta)';
      await record('Identificação veículo (VIN modo 09): $vin');
    } catch (e) { report(e); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> readAdditionalCodes(String mode, String label) async {
    await readDiagnosticMode(mode, label);
  }

  /// Exclusividade da conexão: pausa o agendamento e aguarda o polling atual.
  Future<void> readDiagnosticMode(String mode, String label) async {
    if (!connected || busy || discovering) return;
    timer?.cancel();
    setState(() {
      busy = true;
      readingDiagnosticCodes = true;
      diagnosticProgress = 'Buscando $label...';
      status = 'Consultando $label...';
    });
    try {
      final deadline = DateTime.now().add(const Duration(seconds: 15));
      while (polling && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (polling) throw StateError('Sensores ocupados; tente novamente.');
      if (mounted) setState(() => diagnosticProgress = 'Analisando respostas da central...');
      final response = await obd.command(mode);
      await record('Consulta $label (modo $mode) | bruto: ${response.trim()}');
      final upper = response.toUpperCase();
      if (upper.trim().isEmpty || upper.contains('ERROR') ||
          upper.contains('STOPPED') || upper.contains('UNABLE TO CONNECT') ||
          upper.contains('NO DATA') || upper.trim() == '?') {
        throw StateError('Resposta inválida para $label: ${response.trim()}');
      }
      final marker = {'03': '43', '07': '47', '0A': '4A'}[mode]!;
      if (!upper.replaceAll(RegExp(r'[^0-9A-F]'), '').contains(marker)) {
        throw StateError('Resposta não reconhecida para $label: ${response.trim()}');
      }
      final parsed = v08.parseDtcResponse(response, mode);
      final category = {'03': 'Confirmado', '07': 'Pendente', '0A': 'Permanente'}[mode]!;
      if (!mounted) return;
      setState(() {
        allCodes.removeWhere((e) => e.status == category);
        allCodes.addAll(parsed);
        if (mode == '03') {
          codes = parsed.map((e) => e.code).toList();
        }
        status = '$label: ${parsed.length} código(s) encontrado(s)';
      });
    } catch (e) { report(e); }
    finally {
      if (mounted) setState(() { busy = false; readingDiagnosticCodes = false; diagnosticProgress = ''; });
      if (connected) {
        timer?.cancel();
        timer = Timer.periodic(const Duration(seconds: 3), (_) => poll());
      }
    }
  }

  /// Pausa o polling e aguarda a leitura atual terminar (exclusividade).
  Future<void> pausePolling() async {
    timer?.cancel();
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (polling && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (polling) throw StateError('Comunicação ocupada; tente novamente.');
  }

  void resumePolling() {
    if (connected) {
      timer?.cancel();
      timer = Timer.periodic(const Duration(seconds: 3), (_) => poll());
    }
  }

  /// Freeze frame (modo 02): retrato dos sensores quando a falha foi gravada.
  Future<void> readFreezeFrame() async {
    if (!connected || busy || discovering) return;
    setState(() => busy = true);
    try {
      await pausePolling();
      final result = <String, String>{};
      final dtcRaw = await obd.command('020200');
      final dtcData = obdData(dtcRaw, '42', '02');
      if (dtcData != null && dtcData.length >= 6) {
        final word = int.tryParse(dtcData.substring(2, 6), radix: 16) ?? 0;
        if (word != 0) {
          final prefix = 'PCBU'[(word >> 14) & 3];
          result['Falha do freeze frame'] =
              '$prefix${(word >> 12) & 3}${(word & 0x0FFF).toRadixString(16).toUpperCase().padLeft(3, '0')}';
        }
      }
      for (final pid in ['05', '0C', '0D', '04', '11']) {
        final raw = await obd.command('02${pid}00');
        final data = obdData(raw, '42', pid);
        if (data == null || data.length < 2) continue;
        // Apos 42 <pid> vem o numero do quadro (00); o restante e o dado.
        final value = decodePidValue(pid, '41$pid${data.substring(2)}');
        if (value != null) result[pids[pid]!] = formatPid(pid, value);
      }
      if (!mounted) return;
      setState(() {
        freezeFrame..clear()..addAll(result);
        status = result.isEmpty
            ? 'Freeze frame: nenhum dado armazenado'
            : 'Freeze frame lido (${result.length} itens)';
      });
      await record('Freeze frame: $result');
    } catch (e) { report(e); }
    finally {
      if (mounted) setState(() => busy = false);
      resumePolling();
    }
  }

  /// Le DTCs de cada modulo HS-CAN via UDS 0x19 (somente leitura).
  /// Endereca o modulo com AT SH/AT CRA e restaura o modo funcional ao fim.
  Future<void> readModuleDtcs() async {
    if (!connected || busy || discovering) return;
    setState(() { busy = true; readingModules = true; });
    try {
      await pausePolling();
      final found = <String, List<uds.ModuleDtc>>{};
      final readErrors = <String, String>{};
      final responded = <String>{};
      for (final module in activeModules) {
        if (mounted) {
          setState(() => moduleProgress =
              'Consultando ${module.id} (${module.name})...');
        }
        try {
          await obd.configureCanTarget(module.txId, module.rxId);
          await obd.enterExtendedSession();
          var raw = await obd.command('1902FF');
          if (!uds.udsModuleResponded(raw)) {
            // Alguns modulos (ABS, direcao, airbag) acordam na segunda chamada.
            raw = await obd.command('1902FF');
          }
          final nrc = uds.udsNegativeResponseNrc(raw);
          if (nrc != null) {
            responded.add(module.id);
            readErrors[module.id] = 'servico UDS 19 recusado pela ECU (NRC 0x$nrc)';
          } else if (uds.udsIsValidDtcResponse(raw)) {
            responded.add(module.id);
            found[module.id] = uds.parseUdsDtcResponse(raw, module.id);
          } else if (uds.udsHasPositiveDtcResponse(raw)) {
            // A ECU positiva, mas a resposta 59 02 esta incompleta:
            // nao publicar lista vazia como se significasse zero DTCs.
            responded.add(module.id);
            readErrors[module.id] = 'resposta UDS 59 02 incompleta ou malformada';
          }
          await record('Modulo ${module.id} UDS 19 | bruto: ${raw.trim()}');
        } catch (e) {
          await record('Modulo ${module.id}: consulta UDS nao concluida: $e');
        } finally {
          try { await obd.restoreDefaultSession(); } catch (_) {}
        }
      }
      if (!mounted) return;
      setState(() {
        moduleDtcs..clear()..addAll(found);
        moduleReadErrors..clear()..addAll(readErrors);
        modulesResponded..clear()..addAll(responded);
        status = 'Modulos consultados: ${responded.length} responderam';
      });
    } catch (e) { report(e); }
    finally {
      // Restaura a sessao da ECU antes de voltar ao enderecamento generico.
      try { await obd.restoreDefaultSession(); } catch (_) {}
      try { await obd.restoreCanAddressing(); } catch (_) {}
      if (mounted) {
        setState(() { busy = false; readingModules = false; moduleProgress = ''; });
      }
      resumePolling();
    }
  }

  /// Explorador de DID: le um identificador UDS (servico 22, somente
  /// leitura) do modulo escolhido e mostra os bytes brutos. Serve para
  /// descobrir, no teste real, qual DID traz a marcha atual do TCM e
  /// outros dados proprietarios Ford: o byte que acompanhar a marcha
  /// durante a rodagem e o candidato.
  Future<void> readDid() async {
    if (!connected || busy || discovering) return;
    final did = didController.text.trim().toUpperCase();
    if (!RegExp(r'^[0-9A-F]{4}$').hasMatch(did)) {
      setState(() => didResult = 'Informe um DID de 4 digitos hexadecimais, ex.: F190.');
      return;
    }
    final module = [...uds.hsCanModules, ...uds.msCanModules]
        .firstWhere((m) => m.id == didModuleId);
    setState(() => busy = true);
    try {
      await pausePolling();
      await obd.configureCanTarget(module.txId, module.rxId);
      // Sessao estendida UDS: muitos dados Ford so respondem nela.
      final session = await obd.enterExtendedSession();
      final raw = await obd.command('22$did');
      final bytes = v08.elmPayloadBytes(raw);
      final hex = bytes
          .map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0'))
          .join(' ');
      if (!mounted) return;
      setState(() => didResult = bytes.isEmpty
          ? '${module.id} DID $did: sem resposta (${raw.trim()})'
          : '${module.id} DID $did: $hex');
      await record('DID ${module.id} $did | sessao: ${session.trim()} | bruto: ${raw.trim()}');
    } catch (e) { report(e); }
    finally {
      try { await obd.restoreDefaultSession(); } catch (_) {}
      try { await obd.restoreCanAddressing(); } catch (_) {}
      if (mounted) setState(() => busy = false);
      resumePolling();
    }
  }

  /// Detecta em qual rede o adaptador esta: sonda o PCM (HS-CAN) e o
  /// BCM (MS-CAN) e seleciona a rede que responder. Com adaptador comum,
  /// so a HS responde; com chave HS/MS, responde a posicao da chave.
  Future<void> detectCanNetwork() async {
    if (!connected || busy || discovering) return;
    setState(() => busy = true);
    try {
      await pausePolling();
      Future<bool> probe(uds.FordModuleTarget m) async {
        // Erro de AT SH/CRA e falha de configuracao do adaptador;
        // deve abortar a deteccao, nao parecer ausencia de uma rede.
        try {
          await obd.configureCanTarget(m.txId, m.rxId);
        } catch (_) {
          try { await obd.restoreCanAddressing(); } catch (_) {}
          rethrow;
        }
        try {
          await obd.enterExtendedSession();
          final raw = await obd.command('1902FF');
          await record('Sonda rede ${m.id} | bruto: ${raw.trim()}');
          return uds.udsModuleResponded(raw);
        } catch (e) {
          await record('Sonda rede ${m.id}: ECU sem resposta valida: $e');
          return false;
        } finally {
          try { await obd.restoreDefaultSession(); } catch (_) {}
          try { await obd.restoreCanAddressing(); } catch (_) {}
        }
      }

      String? hsModule;
      for (final module in [uds.hsCanModules[0], uds.hsCanModules[1]]) {
        if (await probe(module)) {
          hsModule = module.id;
          break;
        }
      }
      String? msModule;
      if (hsModule == null) {
        for (final module in [uds.msCanModules[0], uds.msCanModules[1]]) {
          if (await probe(module)) {
            msModule = module.id;
            break;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        if (hsModule != null) {
          canNetwork = 'HS';
          didModuleId = hsModule;
          status = 'Rede HS-CAN detectada (modulo ${hsModule})';
        } else if (msModule != null) {
          canNetwork = 'MS';
          didModuleId = msModule;
          status = 'Rede MS-CAN detectada (modulo ${msModule})';
        } else {
          status = 'Nenhum modulo candidato respondeu. Confira ignicao, chave HS/MS e adaptador.';
        }
      });
    } catch (e) {
      report(e);
    } finally {
      try { await obd.restoreDefaultSession(); } catch (_) {}
      try { await obd.restoreCanAddressing(); } catch (_) {}
      if (mounted) setState(() => busy = false);
      resumePolling();
    }
  }

  /// Identificacao dos modulos (somente leitura): estrategia, calibracao
  /// e numero de serie via DIDs padrao F188, F10A e F18C.
  Future<void> readModuleInfo() async {
    if (!connected || busy || discovering) return;
    setState(() => busy = true);
    try {
      await pausePolling();
      const dids = {'F188': 'Estrategia', 'F10A': 'Calibracao', 'F18C': 'Serie'};
      for (final module in activeModules) {
        try {
          await obd.configureCanTarget(module.txId, module.rxId);
          await obd.enterExtendedSession();
          for (final entry in dids.entries) {
            final raw = await obd.command('22${entry.key}');
            final bytes = v08.elmPayloadBytes(raw);
            final text = bytes.length > 3
                ? String.fromCharCodes(
                    bytes.sublist(3).where((b) => b >= 32 && b < 127)).trim()
                : '';
            await record('Info ${module.id} ${entry.key} | bruto: ${raw.trim()}');
            if (text.isNotEmpty && mounted) {
              setState(() =>
                  moduleInfo['${module.id} ${entry.value}'] = text);
            }
          }
        } catch (e) {
          await record('Info ${module.id}: consulta nao concluida: $e');
        } finally {
          try { await obd.restoreDefaultSession(); } catch (_) {}
        }
      }
      if (mounted) {
        setState(() => status = moduleInfo.isEmpty
            ? 'Modulos nao informaram identificacao'
            : 'Identificacao dos modulos lida');
      }
    } catch (e) { report(e); }
    finally {
      try { await obd.restoreDefaultSession(); } catch (_) {}
      try { await obd.restoreCanAddressing(); } catch (_) {}
      if (mounted) setState(() => busy = false);
      resumePolling();
    }
  }

  /// Limpeza UDS abrangente na rede fisicamente selecionada.
  /// So envia 14FFFFFF a ECUs que responderem positivamente a 19 02.
  /// O comando so e considerado aceito com a resposta positiva 54.
  Future<void> clearModuleDtcs() async {
    if (!connected || busy || discovering || !mounted) return;
    final networkName = canNetwork == 'MS' ? 'MS-CAN' : 'HS-CAN';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Limpeza completa dos módulos'),
        content: Text(
          'A rotina tentara apagar todos os grupos de DTC (14 FFFFFF) '
          'em cada modulo que responder ao diagnostico UDS na rede ' + networkName + '.\n\n'
          'Isso pode apagar codigos e informacoes uteis para diagnostico. '
          'Falhas causadas por defeito ativo podem voltar imediatamente. '
          'A chave HS/MS do adaptador precisa estar na posicao ' + networkName + '.\n\n'
          'Deseja continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Forçar limpeza'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      busy = true;
      readingModules = true;
      moduleProgress = 'Preparando limpeza completa em ' + networkName + '...';
    });
    final accepted = <String>[];
    final rejected = <String>[];
    final skipped = <String>[];
    final verification = <String, List<uds.ModuleDtc>>{};
    final responded = <String>{};
    var restorationFailed = false;
    try {
      await pausePolling();
      // Trava de seguranca: so limpa com carro parado e motor desligado,
      // confirmados por leitura nova de velocidade e RPM.
      final rawSpeed = await obd.command('010D');
      final speedData = obdData(rawSpeed, '41', '0D');
      if (speedData == null || byteAt(speedData, 0) != 0) {
        throw StateError('Limpeza bloqueada: velocidade zero nao confirmada.');
      }
      final rpmRaw = await obd.command('010C');
      final rpmData = obdData(rpmRaw, '41', '0C');
      final rpmA = rpmData == null ? null : byteAt(rpmData, 0);
      final rpmB = rpmData == null ? null : byteAt(rpmData, 2);
      if (rpmA == null || rpmB == null || rpmA * 256 + rpmB != 0) {
        throw StateError('Limpeza bloqueada: motor desligado nao confirmado pelo RPM.');
      }
      for (final module in activeModules) {
        if (!mounted || restorationFailed) break;
        setState(() => moduleProgress =
            'Verificando ' + module.id + ' antes da limpeza...');
        var configured = false;
        try {
          await obd.configureCanTarget(module.txId, module.rxId);
          configured = true;
          await obd.enterExtendedSession();
          final before = await obd.command('1902FF');
          await record('Limpeza ' + module.id + ' - DTCs antes | ' + before.trim());

          final positive = uds.udsIsValidDtcResponse(before);
          if (!positive) {
            skipped.add(module.id);
            await record('Limpeza ' + module.id + ': ignorado; sem resposta positiva 59 02.');
            continue;
          }
          responded.add(module.id);
          setState(() => moduleProgress =
              'Enviando limpeza completa para ' + module.id + '...');
          final clearRaw = await obd.command('14FFFFFF');
          final clearBytes = v08.elmPayloadBytes(clearRaw);
          await record('Limpeza ' + module.id + ' - resposta 14 FFFFFF | ' + clearRaw.trim());
          if (clearBytes.isEmpty || clearBytes[0] != 0x54) {
            rejected.add(module.id + ' (' + (clearRaw.trim().isEmpty ? 'sem resposta' : clearRaw.trim()) + ')');
            continue;
          }
          accepted.add(module.id);

          final after = await obd.command('1902FF');
          await record('Limpeza ' + module.id + ' - verificacao | ' + after.trim());
          if (uds.udsIsValidDtcResponse(after)) {
            verification[module.id] =
                uds.parseUdsDtcResponse(after, module.id);
          } else {
            await record('Limpeza ' + module.id + ': verificacao pos-limpeza inconclusiva; resposta 59 02 ausente ou incompleta.');
          }
        } catch (e) {
          rejected.add(module.id + ' (erro: ' + e.toString() + ')');
          await record('Limpeza ' + module.id + ': falha: ' + e.toString());
        } finally {
          if (configured) {
            try {
              await obd.restoreDefaultSession();
            } catch (e) {
              restorationFailed = true;
              await record('Limpeza ' + module.id + ': falha ao restaurar sessao padrao; sequencia interrompida: ' + e.toString());
            }
          }
          try {
            await obd.restoreCanAddressing();
          } catch (e) {
            restorationFailed = true;
            await record('Limpeza ' + module.id + ': falha ao restaurar enderecamento; sequencia interrompida: ' + e.toString());
          }
        }
      }

      if (!mounted) return;
      setState(() {
        for (final id in responded) {
          modulesResponded.add(id);
        }
        for (final entry in verification.entries) {
          moduleDtcs[entry.key] = entry.value;
        }
        moduleProgress = '';
        status = 'Limpeza ' + networkName + ': ' + accepted.length.toString() +
            ' modulo(s) confirmaram o comando; ' + rejected.length.toString() +
            ' recusaram/falharam; ' + skipped.length.toString() +
            ' sem suporte/resposta UDS.' +
            (restorationFailed ? ' Sequencia interrompida por falha ao restaurar a comunicacao CAN.' : '');
      });
      final reportText = [
        'Limpeza completa na rede ' + networkName,
        'Comando 14 FFFFFF confirmado: ' + (accepted.isEmpty ? 'nenhum' : accepted.join(', ')),
        'Recusaram ou falharam: ' + (rejected.isEmpty ? 'nenhum' : rejected.join('; ')),
        'Ignorados (sem resposta positiva 59 02): ' + (skipped.isEmpty ? 'nenhum' : skipped.join(', ')),
        'DTCs que permaneceram na verificacao:',
        for (final entry in verification.entries)
          entry.key + ': ' + (entry.value.isEmpty ? 'nenhum DTC listado' : entry.value.map((d) => d.code).join(', ')),
        'Modulos sem verificacao pos-limpeza: ' + accepted.where((id) => !verification.containsKey(id)).join(', '),
        'Restauracao de comunicacao: ' + (restorationFailed ? 'falhou durante a sequencia; houve tentativa adicional no encerramento, mas o resultado nao foi confirmado.' : 'sem falhas detectadas durante a sequencia.'),
      ].join('\n');
      await record(reportText);
      if (mounted) {
        showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Resultado da limpeza'),
            content: SingleChildScrollView(child: Text(reportText)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Fechar'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      report(e);
    } finally {
      try { await obd.restoreDefaultSession(); } catch (_) {}
      try { await obd.restoreCanAddressing(); } catch (_) {}
      if (mounted) {
        setState(() {
          busy = false;
          readingModules = false;
          moduleProgress = '';
        });
      }
      resumePolling();
    }
  }

  /// Varredura somente leitura de DIDs candidatos no modulo escolhido,
  /// com sessao estendida. Registra quais respondem para a proxima etapa
  /// (correlacionar o byte que muda com a marcha, andando).
  Future<void> scanDids() async {
    if (!connected || busy || discovering) return;
    final module = [...uds.hsCanModules, ...uds.msCanModules]
        .firstWhere((m) => m.id == didModuleId);
    const candidates = [
      '0200', '0201', '0202', '0300', '0400', '0500', '0600', '0700',
      '0800', '0900', '0A00', '0B00', '0C00', '0D00', '0E00', '0F00',
      '1000', '1100', '1200', '1300', '1400', '1500', '1600', '1700',
      '1800', '1900', '1A00', '1B00', '1C00', '1D00', '1E00', '1F00',
      '2000', '2100', '2200', '2300', '2400', '2500', '2600', '2700',
      '2800', '2900', '2A00', '2B00', '2C00', '2D00', '2E00', '2F00',
    ];
    setState(() { busy = true; didScanResults.clear(); });
    try {
      await pausePolling();
      await obd.configureCanTarget(module.txId, module.rxId);
      await obd.enterExtendedSession();
      for (var i = 0; i < candidates.length; i++) {
        final did = candidates[i];
        if (mounted) {
          setState(() => didScanProgress =
              'Testando $did (${i + 1}/${candidates.length})...');
        }
        final raw = await obd.command('22$did');
        final bytes = v08.elmPayloadBytes(raw);
        final accepted = bytes.length >= 3 && bytes[0] == 0x62;
        await record('Varredura ${module.id} $did | bruto: ${raw.trim()}');
        if (accepted && mounted) {
          final hex = bytes
              .map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0'))
              .join(' ');
          setState(() => didScanResults.add('$did: $hex'));
        }
      }
      if (mounted) {
        setState(() => status = didScanResults.isEmpty
            ? 'Varredura ${module.id}: nenhum DID novo respondeu'
            : 'Varredura ${module.id}: ${didScanResults.length} DIDs responderam');
      }
    } catch (e) { report(e); }
    finally {
      try { await obd.restoreDefaultSession(); } catch (_) {}
      try { await obd.restoreCanAddressing(); } catch (_) {}
      if (mounted) setState(() { busy = false; didScanProgress = ''; });
      resumePolling();
    }
  }

  /// Monitora um DID ao vivo (somente leitura): le varias vezes e
  /// destaca quais bytes mudam. O byte que acompanhar a marcha ou a
  /// temperatura durante a rodagem e o dado procurado.
  Future<void> monitorDid() async {
    if (!connected || busy || discovering) return;
    final did = didController.text.trim().toUpperCase();
    if (!RegExp(r'^[0-9A-F]{4}$').hasMatch(did)) {
      setState(() => didMonitorResult =
          'Informe um DID de 4 digitos hexadecimais para monitorar.');
      return;
    }
    final module = [...uds.hsCanModules, ...uds.msCanModules]
        .firstWhere((m) => m.id == didModuleId);
    setState(() { busy = true; didMonitorResult = 'Monitorando $did...'; });
    try {
      await pausePolling();
      await obd.configureCanTarget(module.txId, module.rxId);
      await obd.enterExtendedSession();
      final samples = <List<int>>[];
      for (var i = 0; i < 30; i++) {
        final raw = await obd.command('22$did');
        final bytes = v08.elmPayloadBytes(raw);
        await record('Monitor ${module.id} $did | bruto: ${raw.trim()}');
        if (bytes.length >= 3 && bytes[0] == 0x62) samples.add(bytes);
        if (mounted) {
          setState(() => didMonitorResult =
              'Monitorando ${module.id} $did: ${samples.length} leituras...');
        }
      }
      if (samples.isEmpty) {
        if (mounted) {
          setState(() => didMonitorResult =
              '${module.id} DID $did nao respondeu no monitoramento.');
        }
        return;
      }
      final length = samples.map((b) => b.length).reduce((a, b) => a > b ? a : b);
      final changing = <int>[];
      for (var i = 3; i < length; i++) {
        final valuesAt = samples
            .where((b) => b.length > i).map((b) => b[i]).toSet();
        if (valuesAt.length > 1) changing.add(i);
      }
      String hexOf(List<int> bytes) => bytes
          .map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0'))
          .join(' ');
      final report = 'Monitor ${module.id} $did: ${samples.length} leituras\n'
          'Primeira: ${hexOf(samples.first)}\n'
          'Ultima: ${hexOf(samples.last)}\n'
          '${changing.isEmpty ? 'Nenhum byte mudou.' : 'Bytes que mudaram (posicao): ${changing.join(', ')}'}';
      if (mounted) setState(() => didMonitorResult = report);
      await record(report);
    } catch (e) { report(e); }
    finally {
      try { await obd.restoreDefaultSession(); } catch (_) {}
      try { await obd.restoreCanAddressing(); } catch (_) {}
      if (mounted) setState(() => busy = false);
      resumePolling();
    }
  }

  /// Varredura fina: testa os 256 DIDs de uma faixa (ex.: 02xx) no
  /// modulo escolhido, somente leitura. Usada depois da varredura
  /// grossa para achar dados ao vivo dentro da faixa que respondeu.
  Future<void> scanDidRange() async {
    if (!connected || busy || discovering) return;
    final prefix = didController.text.trim().toUpperCase();
    if (!RegExp(r'^[0-9A-F]{2}').hasMatch(prefix)) {
      setState(() => didScanProgress =
          'Digite os 2 primeiros digitos da faixa no campo DID, ex.: 02');
      return;
    }
    final base = prefix.substring(0, 2);
    final module = [...uds.hsCanModules, ...uds.msCanModules]
        .firstWhere((m) => m.id == didModuleId);
    setState(() { busy = true; didScanResults.clear(); });
    try {
      await pausePolling();
      await obd.configureCanTarget(module.txId, module.rxId);
      await obd.enterExtendedSession();
      var consecutiveNoResponses = 0;
      for (var i = 0; i < 256; i++) {
        // Mantem a sessao UDS ativa durante uma varredura longa.
        if (i > 0 && i % 20 == 0) {
          try { await obd.command('3E00'); } catch (_) {}
        }
        final did = '$base${i.toRadixString(16).toUpperCase().padLeft(2, '0')}';
        if (mounted && i % 8 == 0) {
          setState(() => didScanProgress =
              'Varredura fina $did (${i + 1}/256)...');
        }
        final raw = await obd.command('22$did');
        final upperRaw = raw.toUpperCase();
        if (upperRaw.contains('NO DATA') || upperRaw.contains('STOPPED') ||
            upperRaw.trim().isEmpty) {
          consecutiveNoResponses++;
        } else {
          consecutiveNoResponses = 0;
        }
        final bytes = v08.elmPayloadBytes(raw);
        if (bytes.length >= 3 && bytes[0] == 0x62) {
          await record('Varredura fina ${module.id} $did | bruto: ${raw.trim()}');
          final hex = bytes
              .map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0'))
              .join(' ');
          if (mounted) setState(() => didScanResults.add('$did: $hex'));
        }
        if (consecutiveNoResponses >= 12) {
          if (mounted) {
            setState(() => status =
                'Varredura interrompida: 12 consultas sem resposta do modulo ${module.id}.');
          }
          break;
        }
      }
      if (mounted && consecutiveNoResponses < 12) {
        setState(() => status =
            'Varredura fina ${module.id} ${base}xx: ${didScanResults.length} DIDs responderam');
      }
    } catch (e) { report(e); }
    finally {
      try { await obd.restoreDefaultSession(); } catch (_) {}
      try { await obd.restoreCanAddressing(); } catch (_) {}
      if (mounted) setState(() { busy = false; didScanProgress = ''; });
      resumePolling();
    }
  }

  Future<void> savePanelCustomization() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('show_gauges', showGauges);
    await prefs.setBool('show_gear', showGear);
    await prefs.setBool('show_health', showHealth);
    await prefs.setBool('show_trip', showTrip);
    await prefs.setInt('accent_index', accentIndex);
    await prefs.setStringList('dashboard_order', dashboardOrder);
  }

  Future<void> saveDashboardOrder() async {
    setState(() => dashboardOrder = [...draftOrder]);
    await savePanelCustomization();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Ordem da tela inicial salva e aplicada.')));
    }
  }

  Widget dashboardBlock(String id) => switch (id) {
        'gauges' => showGauges ? gaugesPanel : const SizedBox.shrink(),
        'gear' => showGear ? gearIndicator : const SizedBox.shrink(),
        'health' => showHealth ? healthPanel : const SizedBox.shrink(),
        'overview' => overview,
        'shortcuts' => v08Shortcuts,
        'trip' => showTrip ? tripStats : const SizedBox.shrink(),
        _ => v08Artwork,
      };

  Future<void> setDriveMode(inc.DriveMode mode) async {
    setState(() => driveMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('drive_mode', mode.index);
    await record('Modo de conducao: ${mode.label}');
  }

  /// Pop-ups de aviso: cada condicao avisa uma vez por sessao.
  bool alertDialogOpen = false;
  void checkAlerts() {
    if (!mounted || !connected || alertDialogOpen) return;
    final temp = values['05'];
    final voltage = values['42'];
    void alert(String key, String title, String body) {
      if (shownAlerts.contains(key) || alertDialogOpen) return;
      shownAlerts.add(key);
      alertDialogOpen = true;
      // Adia para depois do frame atual: abrir dialogo durante a
      // construcao da tela gera erro de InheritedWidget (tela vermelha).
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          alertDialogOpen = false;
          return;
        }
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Entendi')),
            ],
          ),
        );
        alertDialogOpen = false;
      });
      record('Aviso exibido: $title - $body');
    }
    if (temp != null && temp >= 105) {
      alert('temp_alta', 'Temperatura alta',
          'Motor a ${temp.round()} °C. Pare em local seguro e verifique o arrefecimento.');
    }
    if (voltage != null && (values['0C'] ?? 0) > 400 && (voltage < 12.0 || voltage > 15.0)) {
      alert('tensao', 'Tensao eletrica anormal',
          'Tensao em ${voltage.toStringAsFixed(1)} V. Verifique bateria e alternador.');
    }
    if (fuelPercent != null && fuelPercent! <= 1) {
      alert('combustivel_critico', 'Combustivel critico: 1%',
          'Nivel em ${fuelPercent!.round()}%. Abasteca imediatamente para nao ficar na rua e nao danificar a bomba.');
    } else if (fuelPercent != null && fuelPercent! < 15) {
      alert('combustivel', 'Combustivel baixo',
          'Nivel em ${fuelPercent!.round()}%. Programe o abastecimento.');
    }
    if (fuelPercent != null && fuelPercent! > 20) {
      // Reabasteceu: libera os avisos para a proxima vez.
      shownAlerts.remove('combustivel');
      shownAlerts.remove('combustivel_critico');
    }
    if (readiness != null && readiness!.milOn) {
      alert('mil', 'Luz de injecao acesa',
          'Ha falha confirmada registrada. Veja a aba Diagnostico.');
    }
    final oil = inc.oilStatus(
        currentKm: odometerKm,
        lastChangeKm: oilLastChangeKm,
        intervalKm: oilIntervalKm);
    if (odometerKm > 0 && oil.due) {
      alert('oleo', 'Troca de oleo vencida',
          'A troca passou ${-oil.remainingKm} km do intervalo programado.');
    } else if (odometerKm > 0 && oil.soon) {
      alert('oleo_perto', 'Troca de oleo proxima',
          'Faltam ${oil.remainingKm} km para a troca programada.');
    }
  }

  Future<void> saveOilSettings({bool markChanged = false}) async {
    final odo = int.tryParse(odometerController.text.trim()) ?? odometerKm;
    final interval =
        int.tryParse(oilIntervalController.text.trim()) ?? oilIntervalKm;
    setState(() {
      odometerKm = odo;
      oilIntervalKm = interval <= 0 ? 10000 : interval;
      if (markChanged) oilLastChangeKm = odo;
    });
    shownAlerts.remove('oleo');
    shownAlerts.remove('oleo_perto');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('odometer_km', odometerKm);
    await prefs.setInt('oil_interval_km', oilIntervalKm);
    await prefs.setInt('oil_last_change_km', oilLastChangeKm);
    await record(markChanged
        ? 'Oleo trocado aos $odometerKm km; proxima em $oilIntervalKm km'
        : 'Lembrete de oleo atualizado: odometro $odometerKm km, intervalo $oilIntervalKm km');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(markChanged
            ? 'Troca registrada. Proxima em $oilIntervalKm km.'
            : 'Lembrete de oleo salvo.')));
  }

  void calculateFlex() {
    double parse(TextEditingController c) =>
        double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0;
    final gasPrice = parse(gasPriceController);
    final ethanolPrice = parse(ethanolPriceController);
    final gasKmL = parse(gasKmLController);
    final ethanolKmL = parse(ethanolKmLController);
    if (gasPrice <= 0 || ethanolPrice <= 0 || gasKmL <= 0 || ethanolKmL <= 0) {
      setState(() => flexResult = 'Preencha precos e consumos para calcular.');
      return;
    }
    final result = inc.flexCalculator(
        gasPrice: gasPrice,
        ethanolPrice: ethanolPrice,
        gasKmPerLiter: gasKmL,
        ethanolKmPerLiter: ethanolKmL);
    setState(() => flexResult =
        'Vale mais a pena: ${result.best}. '
        'Gasolina R\$ ${result.gasCostPerKm.toStringAsFixed(2)}/km, '
        'etanol R\$ ${result.ethanolCostPerKm.toStringAsFixed(2)}/km. '
        'Relacao de precos: ${(result.priceRatio * 100).round()}% '
        '(regra dos 70%).');
    record('Calculadora flex: $flexResult');
  }

  Future<void> scan() async {
    try {
      final found = await obd.paired();
      if (mounted) setState(() { devices = found; status = 'Selecione um adaptador pareado'; });
    } catch (e) { report(e); }
  }
  void report(Object e) {
    if (mounted) setState(() => status = 'Erro na comunicação: $e');
  }

  Future<void> exportPdf() async {
    try {
      final doc = pw.Document();
      final report = <String>[
        'Ford Diagnostic Pro V0.8 — Relatorio',
        'Gerado em: ' + DateTime.now().toIso8601String(),
        'Distancia estimada: ' + tripKm.toStringAsFixed(2) + ' km',
        'Combustivel estimado: ' + estimatedLiters.toStringAsFixed(2) + ' L',
        'DTCs: ' + allCodes.map((e) => e.code + ' (' + e.status + ')').join(', '),
        'Modulos: ' + moduleDtcs.entries.map((e) => e.key + ': ' + (e.value.isEmpty ? 'sem codigos' : e.value.map((d) => d.code).join(', '))).join(' | '),
        'Sensores (ultima leitura valida): ' + (lastGoodValues.isEmpty ? values : lastGoodValues).toString(),
        'Leituras nao substituem diagnostico profissional.',
      ];
      doc.addPage(pw.MultiPage(build: (_) => [
        for (final line in report) pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 10),
          child: pw.Text(line)),
      ]));
      await Printing.sharePdf(bytes: await doc.save(), filename: 'ford_diagnostic_v08.pdf');
    } catch (e) { report(e); }
  }

  Future<void> copyHistory() async {
    if (history.isEmpty) return;
    await Clipboard.setData(ClipboardData(text:
      'Ford Diagnostic Pro V0.8 - histórico de diagnóstico\n'
      '${history.join('\n')}'));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Histórico copiado. Cole em um arquivo ou mensagem.')));
  }

  /// Copia as ultimas leituras ao vivo em CSV (planilha).
  Future<void> copyLiveCsv() async {
    if (liveRecording.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text:
          'horario,rpm,velocidade_kmh,temperatura_c,tensao_v,admissao_c,carga_pct\n'
          '${liveRecording.join('\n')}'));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gravacao copiada em CSV (${liveRecording.length} amostras).')));
      return;
    }
    final lists = [rpmSamples, speedSamples, temperatureSamples, voltageSamples];
    final rows = lists.map((l) => l.length).reduce(math.max);
    if (rows == 0) return;
    String cell(List<double> l, int i) =>
        i < l.length ? l[i].toStringAsFixed(2) : '';
    final buffer = StringBuffer('amostra,rpm,velocidade_kmh,temperatura_c,tensao_v\n');
    for (var i = 0; i < rows; i++) {
      buffer.writeln('$i,${cell(rpmSamples, i)},${cell(speedSamples, i)},'
          '${cell(temperatureSamples, i)},${cell(voltageSamples, i)}');
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Dados ao vivo copiados em CSV.')));
  }

  Future<void> connect(String address) async {
    if (busy) return;
    lastAddress = address;
    reconnectAttempts = 0;
    setState(() { busy = true; connectingBluetooth = true; status = 'Conectando ao ELM327...'; });
    try {
      await obd.connect(address).timeout(const Duration(seconds: 25));
      if (mounted) setState(() => status = 'Bluetooth conectado. Inicializando OBD-II...');
      await obd.initialize();
      if (!mounted) return;
      setState(() { connected = true; status = 'Conectado'; });
      timer?.cancel();
      setState(() => busy = false);
      await discover();
      await poll();
      timer = Timer.periodic(const Duration(seconds: 3), (_) => poll());
    } catch (e) {
      report(e is TimeoutException
          ? StateError('Tempo esgotado ao conectar ao ELM327. Verifique pareamento e ignição.')
          : e);
      await obd.disconnect();
      if (mounted) setState(() => connected = false);
    }
    finally { if (mounted) setState(() { busy = false; connectingBluetooth = false; }); }
  }
  bool polling = false;
  Future<void> poll() async {
    if (!connected || polling || busy || discovering) return;
    polling = true;
    try {
      for (final pid in pids.keys.where((pid) => supported.contains(pid))) {
        final r = await obd.command('01$pid');
        if (mounted) setState(() => values[pid] = decodePidValue(pid, r));
      }
      final now = DateTime.now();
      final speed = values['0D'];
      final temp = values['05'];
      if (speed != null) {
        speedSamples.add(speed);
        if (speedSamples.length > 60) speedSamples.removeAt(0);
      }
      if (temp != null) {
        temperatureSamples.add(temp);
        if (temperatureSamples.length > 60) temperatureSamples.removeAt(0);
      }
      final rpmNow = values['0C'];
      if (rpmNow != null) {
        rpmSamples.add(rpmNow);
        if (rpmSamples.length > 60) rpmSamples.removeAt(0);
      }
      final voltNow = values['42'];
      if (voltNow != null) {
        voltageSamples.add(voltNow);
        if (voltageSamples.length > 60) voltageSamples.removeAt(0);
      }
      values.forEach((pid, value) {
        if (value == null) return;
        sensorMin[pid] = math.min(sensorMin[pid] ?? value, value);
        sensorMax[pid] = math.max(sensorMax[pid] ?? value, value);
      });
      if (recordingLive) {
        liveRecording.add('${now.toIso8601String()},'
            '${values['0C'] ?? ''},${values['0D'] ?? ''},'
            '${values['05'] ?? ''},${values['42'] ?? ''},'
            '${values['0F'] ?? ''},${values['04'] ?? ''}');
        if (liveRecording.length > 2000) liveRecording.removeAt(0);
      }
      fuelPercent = supported.contains('2F')
          ? v08.fuelLevelPercent(await obd.command('012F')) : null;
      if (supported.contains('10')) {
        final maf = v08.mafGramsPerSecond(await obd.command('0110'));
        currentLph = v08.fuelLitersPerHour(maf, fuelType);
        currentKml = v08.instantaneousKmPerLiter(speed, currentLph);
      } else {
        currentLph = null;
        currentKml = null;
      }
      if (lastTripSample != null && speed != null) {
        final hours = now.difference(lastTripSample!).inMilliseconds / 3600000.0;
        if (hours > 0 && hours < 0.02) {
          tripKm += speed * hours;
          if (currentLph != null) estimatedLiters += currentLph! * hours;
        }
      }
      lastTripSample = now;
      if (mounted) setState(() {});
      checkAlerts();
      if (values.values.any((v) => v != null)) {
        sessionReadings.add('${DateTime.now().toIso8601String()} ${jsonEncode(values)}');
        lastGoodValues = Map.of(values);
      }
      if (sessionReadings.length >= 20) { await record('Amostras sensores: ${jsonEncode(sessionReadings)}'); sessionReadings.clear(); await saveTrip(); }
    } catch (e) {
      timer?.cancel();
      if (mounted) setState(() => connected = false);
      scheduleReconnect();
    }
    finally { polling = false; }
  }
  Future<void> readCodes() => readDiagnosticMode('03', 'Falhas confirmadas');
  Future<void> clearGenericCodes() async {
    if (!connected || busy || discovering) return;
    timer?.cancel();
    // Aguarda a leitura em andamento terminar antes de enviar comandos de escrita.
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (polling && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (polling) {
      report(StateError('Comunicação ocupada. Aguarde e tente novamente.'));
      if (connected) timer = Timer.periodic(const Duration(seconds: 3), (_) => poll());
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    try {
      final rawSpeed = await obd.command('010D');
      final data = obdData(rawSpeed, '41', '0D');
      if (data == null || byteAt(data, 0) != 0) {
        throw StateError('Limpeza bloqueada: velocidade zero não confirmada.');
      }
      final rpmRaw = await obd.command('010C');
      final rpmData = obdData(rpmRaw, '41', '0C');
      final rpmA = rpmData == null ? null : byteAt(rpmData, 0);
      final rpmB = rpmData == null ? null : byteAt(rpmData, 2);
      if (rpmA == null || rpmB == null || rpmA * 256 + rpmB != 0) {
        throw StateError('Limpeza bloqueada: motor desligado não confirmado pelo RPM.');
      }
      if (!mounted) return;
      final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Apagar falhas genéricas?'),
          content: const Text('O comando OBD-II 04 apaga falhas genéricas, dados congelados e monitores de prontidão. '
            'Não corrige defeitos nem garante limpar o TCM. Faça somente com veículo parado, '
            'ignição ligada e motor desligado quando indicado. Confirmar?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar limpeza')),
          ],
        ),
      );
      if (approved != true) return;
      final response = (await obd.command('04')).toUpperCase();
      await record('Modo 04: ' + response);
      if (!RegExp(r'(^|[^0-9A-F])44([^0-9A-F]|$)').hasMatch(response) &&
          !RegExp(r'^44(?:00)*>?\s*$').hasMatch(response.trim())) {
        throw StateError('A ECU não confirmou a limpeza (resposta: $response).');
      }
      final reread = await obd.command('03');
      if (reread.trim().isEmpty || reread.toUpperCase().contains('ERROR') ||
          reread.toUpperCase().contains('NO DATA')) {
        throw StateError('Comando 04 confirmado, mas não foi possível verificar as falhas: $reread');
      }
      final remaining = v08.parseDtcResponse(reread, '03');
      if (mounted) setState(() {
        allCodes.removeWhere((e) => e.status == 'Confirmado');
        allCodes.addAll(remaining);
        codes = remaining.map((e) => e.code).toList();
        status = remaining.isEmpty ? 'Limpeza confirmada; sem DTC confirmado no modo 03'
            : 'Limpeza confirmada; códigos ainda presentes: ' + remaining.length.toString();
      });
      await record('Releitura 03: ' + reread);
    } catch (e) { report(e); }
    finally {
      if (mounted) setState(() => busy = false);
      if (connected) timer = Timer.periodic(const Duration(seconds: 3), (_) => poll());
    }
  }

  /// Tenta reconectar ao ultimo adaptador apos queda de comunicacao.
  void scheduleReconnect() {
    if (reconnecting || lastAddress == null) return;
    if (reconnectAttempts >= 5) {
      if (mounted) setState(() => status = 'Conexão perdida. Toque em Dispositivos pareados para reconectar.');
      return;
    }
    reconnecting = true;
    reconnectAttempts++;
    if (mounted) {
      setState(() => status = 'Conexão perdida. Reconectando (tentativa $reconnectAttempts/5)...');
    }
    Future<void>.delayed(const Duration(seconds: 5), () async {
      reconnecting = false;
      final address = lastAddress;
      if (!mounted || connected || busy || address == null) return;
      try {
        await obd.disconnect();
        await obd.connect(address).timeout(const Duration(seconds: 25));
        await obd.initialize();
        if (!mounted) return;
        reconnectAttempts = 0;
        setState(() { connected = true; status = 'Reconectado'; });
        await discover();
        await poll();
        timer?.cancel();
        timer = Timer.periodic(const Duration(seconds: 3), (_) => poll());
      } catch (_) {
        scheduleReconnect();
      }
    });
  }

  Future<void> disconnect() async {
    timer?.cancel();
    lastAddress = null;
    reconnectAttempts = 0;
    if (sessionReadings.isNotEmpty) { await record('Amostras sensores: ${jsonEncode(sessionReadings)}'); sessionReadings.clear(); }
    await obd.disconnect();
    if (mounted) setState(() { connected = false; status = 'Desconectado'; });
  }
  @override void dispose() {
    timer?.cancel();
    didController.dispose();
    odometerController.dispose();
    oilIntervalController.dispose();
    gasPriceController.dispose();
    ethanolPriceController.dispose();
    gasKmLController.dispose();
    ethanolKmLController.dispose();
    obd.disconnect();
    super.dispose();
  }
  Widget sectionTitle(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Row(children: [Icon(icon, color: const Color(0xFF38C7FF)),
      const SizedBox(width: 9), Expanded(child: Text(title,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)))]));

  Widget panel({required Widget child}) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFF172840),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFF294764))),
    child: child);


  Widget get connectionPanel => panel(child: Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
          color: connected ? const Color(0xFF3AE3A4) : Colors.amber),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(status, maxLines: 4, overflow: TextOverflow.ellipsis),
          Text(adapterKind, style: const TextStyle(fontSize: 12, color: Colors.white60)),
        ])),
      ]),
      if (connectingBluetooth) ...[
        const SizedBox(height: 12),
        const LinearProgressIndicator(),
        const SizedBox(height: 6),
        const Text('Aguarde: estabelecendo comunicação com o adaptador Bluetooth.'),
      ],
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: busy || discovering ? null : scan,
          icon: const Icon(Icons.bluetooth_searching),
          label: const Text('Dispositivos pareados')),
        if (connected) OutlinedButton.icon(onPressed: busy ? null : disconnect,
          icon: const Icon(Icons.link_off), label: const Text('Desconectar')),
      ]),
      if (!connected) ...devices.map((d) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.settings_input_antenna),
        title: Text(d['name'] ?? 'ELM327'),
        subtitle: Text(d['address'] ?? ''),
        onTap: busy || d['address'] == null ? null : () => connect(d['address']!),
        trailing: const Icon(Icons.chevron_right))),
      if (connected) ...[
        const Divider(),
        Text('Adaptador: $adapterInfo'),
        Text('Protocolo: $protocolInfo'),
        Text('PIDs anunciados: ${supported.length}'),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton(onPressed: busy || polling || discovering ? null : discover,
            child: const Text('Descobrir PIDs')),
          OutlinedButton(onPressed: busy || polling || discovering ? null : readVin,
            child: const Text('Consultar VIN')),
        ]),
      ],
      const SizedBox(height: 8),
      const Text('Pareie o ELM327 nas configurações Bluetooth do Android antes de conectar. '
        'A compatibilidade depende do adaptador e do veículo.',
        style: TextStyle(color: Colors.white60, fontSize: 12)),
    ]));

  Widget sensorTile(String pid, IconData icon) {
    final raw = values[pid];
    final available = connected && raw != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF14263E),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF275078))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: const Color(0xFF42CFFF), size: 26),
        const SizedBox(height: 12),
        Text(available ? formatPid(pid, raw) : '—', maxLines: 1,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(pids[pid]!, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        if (sensorMin.containsKey(pid))
          Text('min ${formatPid(pid, sensorMin[pid])} • max ${formatPid(pid, sensorMax[pid])}',
            style: const TextStyle(color: Colors.white38, fontSize: 11)),
      ]));
  }

  IconData iconForPid(String pid) {
    switch (pid) {
      case '05': return Icons.thermostat;
      case '0C': return Icons.speed;
      case '42': return Icons.battery_charging_full;
      case '0D': return Icons.route;
      case '0F': return Icons.air;
      case '11': return Icons.pedal_bike;
      case '0E': return Icons.timeline;
      case '0B': return Icons.compress;
      case '46': return Icons.thermostat_outlined;
      default: return Icons.analytics;
    }
  }

  Widget get sensorGrid => LayoutBuilder(builder: (context, constraints) {
    final width = compactSensors ? constraints.maxWidth : (constraints.maxWidth - 12) / 2;
    final visible = sensorOrder.where((pid) => !hiddenSensors.contains(pid));
    return Wrap(spacing: 12, runSpacing: 12, children: [
      for (final pid in visible)
        SizedBox(width: width, child: sensorTile(pid, iconForPid(pid))),
      if (visible.isEmpty)
        const Text('Nenhum indicador selecionado. Use Personalizar painel.'),
    ]);
  });

  Widget get panelEditor => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      sectionTitle('Personalizar painel', Icons.tune),
      const Text('Arraste o ícone à direita para mudar a ordem. '
        'Use as caixas para mostrar ou ocultar cada indicador.',
        style: TextStyle(color: Colors.white70)),
      const SizedBox(height: 12),
      SizedBox(
        height: sensorOrder.length * 72.0,
        child: ReorderableListView.builder(
          buildDefaultDragHandles: false,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: sensorOrder.length,
          onReorderItem: moveSensor,
          itemBuilder: (context, index) {
            final pid = sensorOrder[index];
            return Card(
              key: ValueKey(pid),
              child: ListTile(
                leading: Checkbox(
                  value: !hiddenSensors.contains(pid),
                  onChanged: (value) {
                    setState(() {
                      if (value == true) {
                        hiddenSensors.remove(pid);
                      } else {
                        hiddenSensors.add(pid);
                      }
                    });
                    savePanelPreferences();
                  },
                ),
                title: Text(pids[pid]!),
                trailing: ReorderableDragStartListener(
                  index: index,
                  child: const Icon(Icons.drag_handle, size: 28),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton.icon(
          onPressed: resetPanel,
          icon: const Icon(Icons.restart_alt),
          label: const Text('Restaurar padrão')),
        FilledButton.icon(
          onPressed: () => setState(() => editingPanel = false),
          icon: const Icon(Icons.check),
          label: const Text('Concluir')),
      ]),
    ],
  );

  /// Indicador de marcha estimada do PowerShift (relacao RPM x velocidade).
  Widget get gearIndicator {
    final rpm = values['0C'];
    final speed = values['0D'];
    final gear = (connected && rpm != null && speed != null)
        ? v08.estimateGear(rpm, speed)
        : null;
    final stopped = connected && (speed == null || speed < 5);
    return panel(child: Row(children: [
      Container(
        width: 76, height: 76,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: gear != null ? const Color(0xFF3AE3A4) : Colors.white24,
            width: 3),
        ),
        alignment: Alignment.center,
        child: Text(
          gear != null ? '$gear' : (stopped ? 'N' : '–'),
          style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w900)),
      ),
      const SizedBox(width: 16),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('MARCHA ESTIMADA', style: TextStyle(
          color: Color(0xFF7DD6FF), letterSpacing: 2, fontSize: 11,
          fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(
          !connected
            ? 'Conecte ao adaptador para estimar a marcha.'
            : gear != null
              ? '${gear}ª marcha engatada (PowerShift DPS6).'
              : stopped
                ? 'Veículo parado ou em neutro.'
                : 'Troca de marcha em andamento.',
          style: const TextStyle(color: Colors.white70, fontSize: 13)),
        const Text('Estimativa pela relação rotação x velocidade; '
          'não é leitura direta do TCM.',
          style: TextStyle(color: Colors.white38, fontSize: 11)),
        const SizedBox(height: 8),
        SegmentedButton<inc.DriveMode>(
          showSelectedIcon: false,
          segments: [
            for (final mode in inc.DriveMode.values)
              ButtonSegment(value: mode, label: Text(mode == inc.DriveMode.sport ? 'Sport' : mode.label)),
          ],
          selected: {driveMode},
          onSelectionChanged: (selection) => setDriveMode(selection.first),
        ),
        const SizedBox(height: 4),
        Text('Modo ${driveMode.label}: subir de marcha perto de '
            '${driveMode.shiftRpm} rpm para o objetivo do modo.',
            style: const TextStyle(color: Colors.white54, fontSize: 11)),
      ])),
    ]));
  }

  /// RPM e velocimetro grandes; abaixo, combustivel e arrefecimento.
  Widget get gaugesPanel => panel(child: Column(children: [
    Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      inc.Gauge(
          value: values['0C'] ?? 0, max: 7000,
          label: 'Rotacao', unit: 'rpm', color: accentColor),
      inc.Gauge(
          value: values['0D'] ?? 0, max: 200,
          label: 'Velocidade', unit: 'km/h', color: accentColor),
    ]),
    const SizedBox(height: 8),
    Row(children: [
      Expanded(child: Chip(
        avatar: const Icon(Icons.local_gas_station, size: 18),
        label: FittedBox(fit: BoxFit.scaleDown, child: Text(fuelPercent == null
            ? 'Combustivel: --'
            : 'Combustivel: ${fuelPercent!.round()}%')))),
      const SizedBox(width: 8),
      Expanded(child: Chip(
        avatar: const Icon(Icons.thermostat, size: 18),
        label: FittedBox(fit: BoxFit.scaleDown, child: Text(values['05'] == null
            ? 'Arrefecimento: --'
            : 'Arrefecimento: ${values['05']!.round()} °C')))),
    ]),
  ]));

  /// Saude do carro a partir dos dados ja lidos.
  Widget get healthPanel {
    final moduleFaults = moduleDtcs.values
        .fold<int>(0, (sum, list) => sum + list.length);
    final report = inc.healthScore(
      milOn: readiness?.milOn ?? false,
      dtcCount: readiness?.dtcCount ?? 0,
      moduleFaultCount: moduleFaults,
      coolantTemp: values['05'],
      voltage: values['42'],
      fuelPercent: fuelPercent,
    );
    final oil = inc.oilStatus(
        currentKm: odometerKm,
        lastChangeKm: oilLastChangeKm,
        intervalKm: oilIntervalKm);
    return panel(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.favorite, color: Color(0xFF3AE3A4)),
        const SizedBox(width: 8),
        Text('Saude do carro: ${report.score}/100 • ${report.label}',
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 8),
      LinearProgressIndicator(
        value: report.score / 100,
        minHeight: 8,
        color: report.score >= 75
            ? const Color(0xFF3AE3A4)
            : report.score >= 50
                ? Colors.amberAccent
                : const Color(0xFFE5484D),
        backgroundColor: Colors.white12,
      ),
      const SizedBox(height: 8),
      if (!connected)
        const Text('Conecte ao adaptador para avaliar com dados reais.',
            style: TextStyle(color: Colors.white70, fontSize: 12))
      else if (report.issues.isEmpty)
        const Text('Nenhum problema detectado nos dados atuais.')
      else
        for (final issue in report.issues) Text('• $issue'),
      const Divider(),
      Row(children: [
        const Icon(Icons.electrical_services, size: 18),
        const SizedBox(width: 6),
        Expanded(child: Text(inc.electricalStatus(
            voltage: values['42'], rpm: values['0C']))),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        const Icon(Icons.settings, size: 18),
        const SizedBox(width: 6),
        Expanded(child: Text(inc.mechanicalStatus(
            coolant: values['05'], intake: values['0F'],
            load: values['04']))),
      ]),
      if (sensorMin.containsKey('42'))
        Text('Tensao na sessao: min ${sensorMin['42']!.toStringAsFixed(1)} V, '
            'max ${sensorMax['42']!.toStringAsFixed(1)} V',
            style: const TextStyle(color: Colors.white54, fontSize: 12)),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: connected && !crankTesting ? crankTest : null,
        icon: const Icon(Icons.battery_charging_full),
        label: Text(crankTesting ? 'Medindo... ligue o motor' : 'Teste de partida (bateria)')),
      if (crankResult.isNotEmpty) Text(crankResult),
      const SizedBox(height: 6),
      Row(children: [
        const Icon(Icons.air, size: 18),
        const SizedBox(width: 6),
        Expanded(child: Text(inc.coolingFanStatus(
            coolant: values['05'], coolantMax: sensorMax['05']))),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        const Icon(Icons.battery_alert_outlined, size: 18),
        const SizedBox(width: 6),
        Expanded(child: Text(inc.parasiticStatus(
            voltageStart: sensorMax['42'], voltageNow: values['42']))),
      ]),
      if (odometerKm > 0) ...[
        const Divider(),
        Text(oil.due
            ? 'Oleo: troca vencida ha ${-oil.remainingKm} km.'
            : 'Oleo: faltam ${oil.remainingKm} km para a troca.'),
      ],
    ]));
  }

  Widget get overview => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFF1266A8), Color(0xFF102844), Color(0xFF0D1829)]),
        border: Border.all(color: const Color(0xFF3179A6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.all(16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('SEU VEÍCULO', style: TextStyle(
              color: Color(0xFF7DD6FF), letterSpacing: 2, fontSize: 11,
              fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('New Fiesta SE 1.6', style: TextStyle(
              fontSize: 23, fontWeight: FontWeight.w900)),
            const Text('2013/2014  •  PowerShift DPS6',
              style: TextStyle(color: Colors.white70)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFF142F49),
                borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Icon(connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                  color: connected ? const Color(0xFF3AE3A4) : Colors.amber),
                const SizedBox(width: 9),
                Expanded(child: Text(connected
                  ? 'ELM327 conectado • dados disponíveis'
                  : 'ELM327 desconectado • conecte para ler dados',
                  style: const TextStyle(fontSize: 12))),
              ])),
          ])),
      ]),
    ),
    const SizedBox(height: 14),
    Row(children: [
      const Expanded(child: Text('Painel de sensores',
        style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
      TextButton.icon(
        onPressed: () => setState(() => editingPanel = !editingPanel),
        icon: Icon(editingPanel ? Icons.close : Icons.tune),
        label: Text(editingPanel ? 'Fechar' : 'Personalizar')),
    ]),
    if (editingPanel) panelEditor else sensorGrid,
    const SizedBox(height: 8),
    Row(children: [
      Expanded(child: OutlinedButton.icon(
        onPressed: () => setState(() => selectedTab = 1),
        icon: const Icon(Icons.bluetooth), label: const Text('Conectar'))),
      const SizedBox(width: 8),
      Expanded(child: FilledButton.icon(
        onPressed: () => setState(() => selectedTab = 2),
        icon: const Icon(Icons.car_repair), label: const Text('Diagnóstico'))),
    ]),
    const SizedBox(height: 10),
    const Text('Indicadores exibem somente leituras reais do adaptador OBD2. '
      'Sem conexão, os valores ficam vazios.',
      style: TextStyle(fontSize: 12, color: Colors.white60)),
  ]);

  Widget get settingsView => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    sectionTitle('Troca de óleo', Icons.oil_barrel_outlined),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: TextField(
          controller: odometerController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              labelText: 'Odômetro atual (km)',
              border: OutlineInputBorder()),
        )),
        const SizedBox(width: 12),
        Expanded(child: TextField(
          controller: oilIntervalController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              labelText: 'Intervalo (km)', border: OutlineInputBorder()),
        )),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        FilledButton(
            onPressed: () => saveOilSettings(),
            child: const Text('Salvar lembrete')),
        const SizedBox(width: 12),
        OutlinedButton(
            onPressed: () => saveOilSettings(markChanged: true),
            child: const Text('Troquei o óleo agora')),
      ]),
      if (oilLastChangeKm > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Última troca registrada: $oilLastChangeKm km.'),
        ),
    ])),
    sectionTitle('Calculadora gasolina ou etanol', Icons.calculate_outlined),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: TextField(
          controller: gasPriceController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              labelText: 'Preço gasolina (R\$)', border: OutlineInputBorder()),
        )),
        const SizedBox(width: 12),
        Expanded(child: TextField(
          controller: ethanolPriceController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              labelText: 'Preço etanol (R\$)', border: OutlineInputBorder()),
        )),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(
          controller: gasKmLController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              labelText: 'Consumo gasolina (km/L)',
              border: OutlineInputBorder()),
        )),
        const SizedBox(width: 12),
        Expanded(child: TextField(
          controller: ethanolKmLController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              labelText: 'Consumo etanol (km/L)',
              border: OutlineInputBorder()),
        )),
      ]),
      const SizedBox(height: 12),
      FilledButton.icon(
          onPressed: calculateFlex,
          icon: const Icon(Icons.local_gas_station),
          label: const Text('Calcular')),
      if (flexResult.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(flexResult),
      ],
    ])),
    sectionTitle('Personalização do painel principal', Icons.dashboard_customize_outlined),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Cor tema dos medidores',
          style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Wrap(spacing: 10, children: [
        for (var i = 0; i < accentColors.length; i++)
          InkWell(
            onTap: () {
              setState(() => accentIndex = i);
              savePanelCustomization();
            },
            child: Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: accentColors[i],
                shape: BoxShape.circle,
                border: Border.all(
                  color: accentIndex == i ? Colors.white : Colors.white24,
                  width: accentIndex == i ? 3 : 1),
              ),
              child: accentIndex == i
                  ? const Icon(Icons.check, color: Colors.black54)
                  : null,
            ),
          ),
      ]),
      const Divider(),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Medidores RPM e velocímetro'),
        value: showGauges,
        onChanged: (v) {
          setState(() => showGauges = v);
          savePanelCustomization();
        }),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Marcador de marcha e modos'),
        value: showGear,
        onChanged: (v) {
          setState(() => showGear = v);
          savePanelCustomization();
        }),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Saúde do carro'),
        value: showHealth,
        onChanged: (v) {
          setState(() => showHealth = v);
          savePanelCustomization();
        }),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Estatísticas de viagem'),
        value: showTrip,
        onChanged: (v) {
          setState(() => showTrip = v);
          savePanelCustomization();
        }),
      const Divider(),
      const Text('Ordem dos cartões da tela inicial',
          style: TextStyle(fontWeight: FontWeight.bold)),
      const Text('Arraste cada cartão para a posição que quiser '
          'e toque em Salvar para aplicar.',
          style: TextStyle(color: Colors.white54, fontSize: 12)),
      const SizedBox(height: 8),
      ReorderableListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        onReorder: (oldIndex, newIndex) {
          setState(() {
            if (newIndex > oldIndex) newIndex -= 1;
            final item = draftOrder.removeAt(oldIndex);
            draftOrder.insert(newIndex, item);
          });
        },
        children: [
          for (var i = 0; i < draftOrder.length; i++)
            Card(
              key: ValueKey(draftOrder[i]),
              margin: const EdgeInsets.symmetric(vertical: 3),
              child: ListTile(
                dense: true,
                leading: ReorderableDragStartListener(
                  index: i,
                  child: const Icon(Icons.drag_handle),
                ),
                title: Text(dashboardBlocks[draftOrder[i]]!),
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: FilledButton.icon(
          onPressed: saveDashboardOrder,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Salvar ordem'))),
        const SizedBox(width: 10),
        OutlinedButton(
          onPressed: () => setState(
              () => draftOrder = dashboardBlocks.keys.toList()),
          child: const Text('Padrão')),
      ]),
      const SizedBox(height: 8),
      const Text('Os sensores individuais continuam personalizáveis '
        'na seção Aparência abaixo: reordenar, ocultar e lista ou grade.',
        style: TextStyle(color: Colors.white54, fontSize: 12)),
    ])),
    sectionTitle('Aparência do aplicativo', Icons.palette_outlined),
    panel(child: Column(children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Exibir imagem do veículo'),
        subtitle: const Text('Mostra a imagem no topo do painel'),
        value: showVehicleBanner,
        onChanged: (value) => updateLayout(banner: value)),
      const Divider(),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Indicadores em lista'),
        subtitle: const Text('Um sensor por linha, em vez de duas colunas'),
        value: compactSensors,
        onChanged: (value) => updateLayout(compact: value)),
      const Divider(),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.drag_indicator),
        title: const Text('Reorganizar indicadores'),
        subtitle: const Text('Arrastar, ocultar ou restaurar os sensores'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => setState(() {
          selectedTab = 0;
          editingPanel = true;
        })),
    ])),
    sectionTitle('Sobre o diagnóstico', Icons.info_outline),
    panel(child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Ford Diagnostic Pro V0.8 • Em desenvolvimento',
        style: TextStyle(fontWeight: FontWeight.bold)),
      SizedBox(height: 8),
      Text('Leitura OBD-II genérica e limpeza de falhas pelo modo 04, '
        'com confirmação e verificações de segurança. Funções Ford aprimoradas, '
        'TCM, adaptações e programação ainda não estão implementadas.'),
      SizedBox(height: 8),
      Text('Não utilize o aplicativo para decisões críticas de segurança '
        'sem confirmar os resultados com equipamento de diagnóstico validado.',
        style: TextStyle(color: Colors.amberAccent)),
    ])),
  ]);

  Widget get diagnostics => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    sectionTitle('Diagnóstico do motor', Icons.car_repair),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FilledButton.icon(
        onPressed: connected && !busy && !polling && !discovering ? readCodes : null,
        icon: const Icon(Icons.manage_search), label: const Text('Ler falhas confirmadas (03)')),
      const SizedBox(height: 12),
      if (readingDiagnosticCodes) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 8),
        Text(diagnosticProgress, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
      ],
      if (!readingDiagnosticCodes && allCodes.isEmpty)
        const Text('Nenhum código exibido. Execute a leitura para consultar.'),
      for (final entry in allCodes) Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.warning_amber_rounded, color: Colors.amber),
                const SizedBox(width: 8),
                Expanded(child: Text(entry.code,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                Text(entry.status),
              ]),
              const SizedBox(height: 8),
              Text(entry.description),
              const SizedBox(height: 4),
              const Text('Origem: diagnóstico OBD-II genérico',
                  style: TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text('Pesquisar este código no Google'),
                onPressed: () async {
                  final uri = Uri.parse(entry.googleUrl);
                  try {
                    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
                    if (!opened) throw StateError('Navegador indisponível');
                  } catch (_) {
                    await Clipboard.setData(ClipboardData(text: entry.googleUrl));
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Não foi possível abrir o navegador. Link copiado.')));
                  }
                },
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(
          onPressed: connected && !busy && !polling && !discovering
            ? () => readAdditionalCodes('07', 'Falhas pendentes') : null,
          child: const Text('Pendentes (07)')),
        OutlinedButton(
          onPressed: connected && !busy && !polling && !discovering
            ? () => readAdditionalCodes('0A', 'Falhas permanentes') : null,
          child: const Text('Permanentes (0A)')),
      ]),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: connected && !busy && !polling && !discovering ? clearGenericCodes : null,
        icon: const Icon(Icons.delete_outline),
        label: const Text('Apagar falhas genéricas (04)'),
      ),
      const SizedBox(height: 8),
      const Text('Códigos 03, 07 e 0A exibidos e armazenados. Acesso aprimorado ao TCM ainda não disponível.',
        style: TextStyle(color: Colors.white60, fontSize: 12)),
    ])),
    sectionTitle('Prontidão e freeze frame', Icons.fact_check_outlined),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (readiness == null)
        const Text('Monitores de prontidão: conecte para consultar (PID 0101).')
      else ...[
        Text(readiness!.milOn
            ? 'Luz de injeção (MIL): ACESA'
            : 'Luz de injeção (MIL): apagada',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: readiness!.milOn ? Colors.amberAccent : null)),
        Text('DTCs confirmados informados pela ECU: ${readiness!.dtcCount}'),
        Text('Monitores prontos: ${readiness!.monitorsReady}/${readiness!.monitorsTotal}'),
      ],
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: connected && !busy && !polling && !discovering
            ? readFreezeFrame : null,
        icon: const Icon(Icons.camera_alt_outlined),
        label: const Text('Ler freeze frame (modo 02)')),
      if (freezeFrame.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final entry in freezeFrame.entries)
          Text('${entry.key}: ${entry.value}'),
      ],
    ])),
    sectionTitle('Módulos Ford (HS-CAN)', Icons.memory),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Leitura de falhas por módulo via UDS, somente leitura. '
        'PCM, TCM, ABS, direção e airbag ficam na rede HS-CAN.',
        style: TextStyle(color: Colors.white70, fontSize: 12)),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'HS', label: Text('HS-CAN')),
          ButtonSegment(value: 'MS', label: Text('MS-CAN (chave)')),
        ],
        selected: {canNetwork},
        showSelectedIcon: false,
        onSelectionChanged: (selection) => setState(() {
          canNetwork = selection.first;
          didModuleId = activeModules.first.id;
        }),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: connected && !busy && !polling && !discovering
            ? detectCanNetwork : null,
        icon: const Icon(Icons.radar_outlined),
        label: const Text('Detectar rede do adaptador')),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: connected && !busy && !polling && !discovering
            ? readModuleDtcs : null,
        icon: const Icon(Icons.hub_outlined),
        label: const Text('Ler falhas dos módulos')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.lock_outline),
        label: const Text('Limpeza UDS desativada ate validacao de seguranca')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: connected && !busy && !polling && !discovering
            ? readModuleInfo : null,
        icon: const Icon(Icons.badge_outlined),
        label: const Text('Identificacao dos modulos da rede selecionada')),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: connected && !busy && !discovering ? readAllConfig : null,
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('Ler configuracao completa')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: connected && !busy && !discovering ? moduleSelfTest : null,
        icon: const Icon(Icons.health_and_safety_outlined),
        label: const Text('Autoteste dos modulos (somente leitura)')),
      if (selfTestReport.isNotEmpty) ...[
        const SizedBox(height: 8),
        SelectableText(selfTestReport,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
      ],
      if (configReport.isNotEmpty) ...[
        const SizedBox(height: 8),
        SelectableText(configReport,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
      ],
      for (final entry in moduleInfo.entries) ...[
        const SizedBox(height: 4),
        SelectableText('${entry.key}: ${entry.value}',
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
      ],
      if (readingModules) ...[
        const SizedBox(height: 12),
        const LinearProgressIndicator(),
        const SizedBox(height: 8),
        Text(moduleProgress),
      ],
      for (final module in activeModules)
        if (modulesResponded.contains(module.id) ||
            moduleDtcs.containsKey(module.id)) ...[
          const Divider(),
          Text('${module.id} — ${module.name}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
          if (!modulesResponded.contains(module.id))
            const Text('Sem resposta do módulo.')
          else if (moduleReadErrors.containsKey(module.id))
            Text('ECU respondeu, mas ${moduleReadErrors[module.id]}.')
          else if ((moduleDtcs[module.id] ?? []).isEmpty)
            const Text('Nenhuma falha armazenada.')
          else
            for (final dtc in moduleDtcs[module.id]!)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.warning_amber_rounded,
                    color: Colors.amber),
                title: Text('${dtc.code} • ${dtc.statusLabel}'),
                subtitle: Text(dtc.description),
              ),
        ],
    ])),
    sectionTitle('Configuracao do carro', Icons.tune_outlined),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.15),
          border: Border.all(color: Colors.amber),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          'ATENCAO: ativar funcoes escondidas escreve na configuracao '
          'central do carro (BCM, rede MS-CAN). Antes de qualquer escrita: '
          'backup da configuracao atual, bateria boa e adaptador com chave '
          'HS/MS em MS-CAN. Valor errado pode deixar modulo inconsistente.',
        ),
      ),
      const SizedBox(height: 12),
      const Text('Funcoes conhecidas do Fiesta (configuracao central):',
        style: TextStyle(fontWeight: FontWeight.bold)),
      const ListTile(contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.lock_outline),
        title: Text('Travamento automatico ao andar'),
        subtitle: Text('Automatic locking by speed')),
      const ListTile(contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.window_outlined),
        title: Text('Vidros pelo controle (global open/close)'),
        subtitle: Text('Depende do modulo dos vidros do carro')),
      const ListTile(contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.notifications_none_outlined),
        title: Text('Buzina ao travar'),
        subtitle: Text('Horn chirp on locking')),
      const ListTile(contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.shield_outlined),
        title: Text('Alarme'),
        subtitle: Text('Depende do hardware instalado')),
      OutlinedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.lock_outline),
        label: const Text('Ativar travamento automatico (aguardando adaptador MS-CAN)')),
    ])),
    sectionTitle('Funcoes de servico', Icons.build_outlined),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.15),
          border: Border.all(color: Colors.amber),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.warning_amber_rounded, color: Colors.amber),
          SizedBox(width: 10),
          Expanded(child: Text(
            'ATENCAO: funcoes de servico escrevem nos modulos do carro. '
            'Use somente com o carro parado, freio de estacionamento acionado, '
            'bateria boa e sem falha ativa. Nao desligue a ignicao nem '
            'desconecte o adaptador durante um procedimento. '
            'Aprendizado de embreagem interrompido pode deixar o cambio '
            'pior ate o procedimento ser concluido.',
            style: TextStyle(fontWeight: FontWeight.bold))),
        ]),
      ),
      const SizedBox(height: 12),
      const Text('Antes de qualquer funcao:', style: TextStyle(fontWeight: FontWeight.bold)),
      const Text('1. Carro parado em local plano, alavanca em P e freio acionado.'),
      const Text('2. Motor desligado e ignicao ligada, salvo quando o procedimento pedir o contrario.'),
      const Text('3. Bateria acima de 12 V e adaptador bem encaixado.'),
      const Text('4. Leia e guarde as falhas antes de apagar qualquer coisa.'),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: connected && !busy && !polling && !discovering
            ? clearModuleDtcs : null,
        icon: const Icon(Icons.delete_outline),
        label: const Text('Apagar falhas dos modulos da rede selecionada')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.restart_alt),
        label: Text('Reset KAM do TCM (em pesquisa)')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.school_outlined),
        label: Text('Aprendizado adaptativo da embreagem (em pesquisa)')),
      const SizedBox(height: 8),
      const Text('Reset KAM e aprendizado adaptativo ficam desativados ate '
        'os codigos internos Ford serem confirmados com seguranca. '
        'Nenhum comando de rotina e enviado por chute.',
        style: TextStyle(color: Colors.white60, fontSize: 12)),
    ])),
    sectionTitle('Explorador de DID (descoberta)', Icons.search),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Leitura UDS somente leitura (serviço 22) para descobrir '
        'dados proprietários Ford, como a marcha real do TCM. '
        'Exemplo seguro para testar a comunicação: DID F190 (VIN) no PCM.',
        style: TextStyle(color: Colors.white70, fontSize: 12)),
      const SizedBox(height: 12),
      Row(children: [
        DropdownButton<String>(
          value: didModuleId,
          items: [
            for (final m in activeModules)
              DropdownMenuItem(value: m.id, child: Text(m.id)),
          ],
          onChanged: (value) =>
              setState(() => didModuleId = value ?? didModuleId),
        ),
        const SizedBox(width: 12),
        Expanded(child: TextField(
          controller: didController,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'DID (4 hex)',
            hintText: 'F190',
            border: OutlineInputBorder(),
          ),
        )),
        const SizedBox(width: 12),
        FilledButton(
          onPressed: connected && !busy && !polling && !discovering
              ? readDid : null,
          child: const Text('Ler')),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final quick in ['F190', 'F188', 'F10A', 'F18C', 'F40C', 'F40D'])
          ActionChip(
            label: Text(quick),
            onPressed: () => setState(() => didController.text = quick),
          ),
      ]),
      if (didResult.isNotEmpty) ...[
        const SizedBox(height: 12),
        SelectableText(didResult,
          style: const TextStyle(fontFamily: 'monospace')),
      ],
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: connected && !busy && !polling && !discovering
            ? scanDids : null,
        icon: const Icon(Icons.radar_outlined),
        label: const Text('Varredura de DIDs do modulo (somente leitura)')),
      if (didScanProgress.isNotEmpty) ...[
        const SizedBox(height: 8),
        const LinearProgressIndicator(),
        const SizedBox(height: 4),
        Text(didScanProgress),
      ],
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: connected && !busy && !polling && !discovering
            ? scanDidRange : null,
        icon: const Icon(Icons.zoom_in_outlined),
        label: const Text('Varredura fina da faixa do DID (256 codigos)')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: connected && !busy && !polling && !discovering
            ? monitorDid : null,
        icon: const Icon(Icons.monitor_heart_outlined),
        label: const Text('Monitorar DID ao vivo (30 leituras)')),
      if (didMonitorResult.isNotEmpty) ...[
        const SizedBox(height: 8),
        SelectableText(didMonitorResult,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
      ],
      for (final result in didScanResults) ...[
        const SizedBox(height: 4),
        SelectableText(result,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
      ],
    ])),
    sectionTitle('PowerShift DPS6 / TCM', Icons.settings),
    panel(child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Monitoramento avançado Ford — em desenvolvimento',
        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.amberAccent)),
      SizedBox(height: 8),
      Text('As falhas do TCM já podem ser lidas acima, por módulo. '
        'Temperatura da transmissão, atuadores, adaptações e procedimentos '
        'de aprendizagem ainda NÃO estão disponíveis.'),
      SizedBox(height: 8),
      Text('Não execute comandos de programação ou testes ativos com adaptador não validado.',
        style: TextStyle(color: Colors.white70)),
    ])),
    sectionTitle('Catálogo de módulos Ford', Icons.memory),
    panel(child: Column(children: [
      const Text('Lista informativa, não representa módulos detectados.',
        style: TextStyle(color: Colors.amberAccent)),
      ...fordModules.map((m) => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.lock_outline),
        title: Text('${m.id} — ${m.name}'),
        subtitle: Text(m.bus),
        children: [Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(m.notes))])),
    ])),
  ]);

  Widget get historyView => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    sectionTitle('Histórico local', Icons.history),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      OutlinedButton.icon(
        onPressed: exportPdf,
        icon: const Icon(Icons.picture_as_pdf),
        label: const Text('Exportar relatório PDF')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: history.isEmpty ? null : copyHistory,
        icon: const Icon(Icons.copy_all),
        label: const Text('Copiar histórico para exportar')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => setState(() {
          recordingLive = !recordingLive;
          if (recordingLive) liveRecording.clear();
        }),
        icon: Icon(recordingLive ? Icons.stop_circle_outlined : Icons.fiber_manual_record),
        label: Text(recordingLive
            ? 'Parar gravacao (${liveRecording.length} amostras)'
            : 'Gravar dados ao vivo')),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: copyLiveCsv,
        icon: const Icon(Icons.table_chart_outlined),
        label: const Text('Copiar dados ao vivo (CSV)')),
      const SizedBox(height: 8),
      Text('${history.length} registros armazenados neste aparelho'),
      const SizedBox(height: 8),
      if (history.isEmpty)
        const Text('Nenhuma consulta registrada ainda.')
      else
        ...history.take(100).map((h) => ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(h.length > 100 ? '${h.substring(0, 100)}…' : h),
          children: [SelectableText(h)])),
    ])),
    const SizedBox(height: 12),
    const Text('Exportação: copie o histórico e cole em um arquivo de texto, '
      'e-mail ou mensagem. Não há envio automático de dados.',
      style: TextStyle(color: Colors.white60, fontSize: 12)),
  ]);

  Widget get tripStats => panel(child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Estatísticas da sessão', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      Text('Distância: ' + tripKm.toStringAsFixed(2) + ' km'),
      Text('Combustível (estimado): ' + estimatedLiters.toStringAsFixed(2) + ' L'),
      Text('Consumo médio: ' + (estimatedLiters > 0 ? (tripKm / estimatedLiters).toStringAsFixed(1) + ' km/L' : 'Indisponível')),
      Text('Consumo instantâneo: ' + (currentKml == null ? 'Indisponível' : currentKml!.toStringAsFixed(1) + ' km/L')),
      Text('Nível de combustível: ' + (fuelPercent == null ? 'Indisponível' : fuelPercent!.toStringAsFixed(1) + ' %')),
      DropdownButton<v08.FuelType>(
        value: fuelType,
        items: const [
          DropdownMenuItem(value: v08.FuelType.gasoline, child: Text('Gasolina')),
          DropdownMenuItem(value: v08.FuelType.ethanol, child: Text('Etanol')),
        ],
        onChanged: (value) { if (value != null) setState(() { fuelType = value; currentLph = null; currentKml = null; lastTripSample = null; }); },
      ),
      const Text('Consumo estimado pelo MAF, não calibrado para misturas flex ou enriquecimento.',
        style: TextStyle(fontSize: 12, color: Colors.amberAccent)),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: resetTrip,
        icon: const Icon(Icons.restart_alt),
        label: const Text('Zerar estatísticas da viagem')),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => setState(() {
          speedSamples.clear();
          temperatureSamples.clear();
          rpmSamples.clear();
          voltageSamples.clear();
        }),
        icon: const Icon(Icons.restart_alt),
        label: const Text('Zerar graficos')),
      const SizedBox(height: 8),
      const Text('Velocidade • últimas 60 leituras'),
      if (speedSamples.length >= 2)
        Text('mín ${speedSamples.reduce(math.min).round()} • máx ${speedSamples.reduce(math.max).round()} km/h',
          style: const TextStyle(fontSize: 12, color: Colors.white60)),
      SizedBox(height: 100, child: CustomPaint(
        painter: _V08LinePainter(speedSamples), child: const SizedBox.expand())),
      const SizedBox(height: 8),
      const Text('Temperatura do motor • últimas 60 leituras'),
      if (temperatureSamples.length >= 2)
        Text('mín ${temperatureSamples.reduce(math.min).round()} • máx ${temperatureSamples.reduce(math.max).round()} °C',
          style: const TextStyle(fontSize: 12, color: Colors.white60)),
      SizedBox(height: 100, child: CustomPaint(
        painter: _V08LinePainter(temperatureSamples), child: const SizedBox.expand())),
      const SizedBox(height: 8),
      const Text('Rotacao do motor • ultimas 60 leituras'),
      if (rpmSamples.length >= 2)
        Text('min ${rpmSamples.reduce(math.min).round()} • max ${rpmSamples.reduce(math.max).round()} rpm',
          style: const TextStyle(fontSize: 12, color: Colors.white60)),
      SizedBox(height: 100, child: CustomPaint(
        painter: _V08LinePainter(rpmSamples), child: const SizedBox.expand())),
      const SizedBox(height: 8),
      const Text('Tensao da bateria • ultimas 60 leituras'),
      if (voltageSamples.length >= 2)
        Text('min ${voltageSamples.reduce(math.min).toStringAsFixed(1)} • max ${voltageSamples.reduce(math.max).toStringAsFixed(1)} V',
          style: const TextStyle(fontSize: 12, color: Colors.white60)),
      SizedBox(height: 100, child: CustomPaint(
        painter: _V08LinePainter(voltageSamples), child: const SizedBox.expand())),
    ],
  ));

  Widget get v08Artwork => panel(child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Identidade visual V0.8', style: TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Center(child: SizedBox(
        height: 170,
        child: SvgPicture.asset(
          'assets/design_v08/splash_preview.svg',
          fit: BoxFit.contain,
          placeholderBuilder: (_) => const Icon(Icons.directions_car, size: 70),
        ),
      )),
      const Text('Arte vetorial de referência integrada ao aplicativo.',
        style: TextStyle(fontSize: 12, color: Colors.white70)),
    ],
  ));

  Widget get v08Shortcuts => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    sectionTitle('Acesso rápido • V0.8', Icons.grid_view_rounded),
    LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - 12) / 2;
      final items = <(String, IconData, int)>[
        ('Conectar ELM327', Icons.bluetooth_connected, 1),
        ('Códigos de falha', Icons.car_repair, 2),
        ('Sensores em tempo real', Icons.monitor_heart, 0),
        ('Módulos Ford', Icons.memory, 2),
        ('Estatísticas de viagem', Icons.route, 0),
        ('Histórico e relatórios', Icons.description_outlined, 3),
      ];
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final item in items) SizedBox(width: w, child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() => selectedTab = item.$3),
          child: Container(
            height: 116, padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF172840),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFF295C8D))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(item.$2, color: const Color(0xFF42CFFF), size: 30),
              const Spacer(),
              Text(item.$1, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        )),
      ]);
    }),
    sectionTitle('Indicadores adicionais • V0.8', Icons.analytics_outlined),
    panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Combustível: ' + (connected && fuelPercent != null ? fuelPercent!.toStringAsFixed(1) + ' %' : 'Indisponível')),
      const SizedBox(height: 6),
      Text('Distância percorrida: ' + (connected ? tripKm.toStringAsFixed(2) + ' km (estimada)' : 'Indisponível')),
      const SizedBox(height: 6),
      Text('Consumo instantâneo: ' + (connected && currentKml != null ? currentKml!.toStringAsFixed(1) + ' km/L (estimado)' : 'Indisponível')),
      const SizedBox(height: 6),
      const Text('Temperatura PowerShift: indisponível • PID do TCM não validado',
        style: TextStyle(color: Colors.amberAccent)),
    ])),
  ]);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Ford Diagnostic Pro'),
      actions: [
        Padding(padding: const EdgeInsets.only(right: 14),
          child: Icon(connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
            color: connected ? const Color(0xFF3AE3A4) : Colors.white54)),
      ]),
    body: ListView(
      key: ValueKey('tela_$selectedTab'),
      padding: const EdgeInsets.all(16),
      children: [
      if (selectedTab == 0)
        for (final id in dashboardOrder) dashboardBlock(id),
      if (selectedTab == 1) connectionPanel,
      if (selectedTab == 2) diagnostics,
      if (selectedTab == 3) historyView,
      if (selectedTab == 4) settingsView,
      const SizedBox(height: 18),
      const Text('V0.8 • DIAGNÓSTICO OBD-II GENÉRICO\n'
        'Limpeza genérica 04 com confirmação; testes ativos, adaptações e programação bloqueados.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white54, fontSize: 11)),
    ]),
    bottomNavigationBar: NavigationBar(
      selectedIndex: selectedTab,
      onDestinationSelected: (index) => setState(() => selectedTab = index),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Painel'),
        NavigationDestination(icon: Icon(Icons.bluetooth), label: 'Conexão'),
        NavigationDestination(icon: Icon(Icons.car_repair), label: 'Diagnóstico'),
        NavigationDestination(icon: Icon(Icons.history), label: 'Histórico'),
        NavigationDestination(icon: Icon(Icons.tune), label: 'Ajustes'),
      ]),
  );
}


class _V08LinePainter extends CustomPainter {
  final List<double> data;
  _V08LinePainter(this.data);
  @override void paint(Canvas canvas, Size size) {
    if (data.length < 2) return;
    final minVal = data.reduce(math.min);
    final maxVal = data.reduce(math.max);
    final range = math.max(1.0, maxVal - minVal);
    final path = Path();
    for (var i = 0; i < data.length; i++) {
      final x = size.width * i / (data.length - 1);
      final y = size.height - ((data[i] - minVal) / range * (size.height - 8)) - 4;
      if (i == 0) { path.moveTo(x, y); } else { path.lineTo(x, y); }
    }
    canvas.drawPath(path, Paint()
      ..color = const Color(0xFF42CFFF)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke);
  }
  @override bool shouldRepaint(covariant _V08LinePainter oldDelegate) => true;
}
