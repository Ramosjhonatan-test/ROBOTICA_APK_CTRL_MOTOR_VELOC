import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:permission_handler/permission_handler.dart';

class MotorControlPage extends StatefulWidget {
  const MotorControlPage({super.key});

  @override
  State<MotorControlPage> createState() => _MotorControlPageState();
}

class _MotorControlPageState extends State<MotorControlPage> with SingleTickerProviderStateMixin {
  BluetoothConnection? connection;
  BluetoothDevice? connectedDevice;
  bool isConnecting = false;
  bool isScanning = false;
  List<BluetoothDevice> discoveryDevices = [];

  // Motor State
  bool isRunning = false;
  double speed = 0; // 0 to 255
  bool isClockwise = true;
  int objectCount = 0;
  String _incomingBuffer = "";

  bool get isConnected => connection != null && connection!.isConnected;

  @override
  void initState() {
    super.initState();
    _requestPermissions();
  }

  Future<void> _requestPermissions() async {
    await [
      Permission.bluetooth,
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.location,
    ].request();
  }

  void _showTopNotification(String message, IconData icon, Color color) {
    OverlayEntry? overlayEntry;
    overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + 10,
        left: 20,
        right: 20,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
            decoration: BoxDecoration(
              color: const Color(0xFF16213E).withOpacity(0.95),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color.withOpacity(0.5)),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 5))
              ],
            ),
            child: Row(
              children: [
                Icon(icon, color: color, size: 28),
                const SizedBox(width: 15),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    Overlay.of(context).insert(overlayEntry);
    Future.delayed(const Duration(seconds: 3), () {
      overlayEntry?.remove();
    });
  }

  void _sendMessage(String text) async {
    if (isConnected) {
      connection!.output.add(Uint8List.fromList(utf8.encode("$text\n")));
      await connection!.output.allSent;
    }
  }

  void _updateMotor() {
    if (!isRunning) {
      _sendMessage("STOP");
    } else {
      String dir = isClockwise ? "CW" : "CCW";
      _sendMessage("DIR:$dir");
      _sendMessage("SPD:${speed.toInt()}");
    }
  }

  void _showDeviceList() async {
    List<BluetoothDevice> bondedDevices = await FlutterBluetoothSerial.instance.getBondedDevices();
    setState(() => discoveryDevices = bondedDevices);

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16213E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      builder: (context) => Container(
        padding: const EdgeInsets.all(25),
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Container(width: 50, height: 5, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10))),
            const SizedBox(height: 20),
            const Text("VINCULAR MÓDULO", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            Expanded(
              child: ListView.builder(
                itemCount: discoveryDevices.length,
                itemBuilder: (context, index) {
                  BluetoothDevice device = discoveryDevices[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(15)),
                    child: ListTile(
                      leading: const CircleAvatar(backgroundColor: Colors.blueAccent, child: Icon(Icons.bluetooth, color: Colors.white)),
                      title: Text(device.name ?? "Dispositivo", style: const TextStyle(color: Colors.white)),
                      subtitle: Text(device.address, style: const TextStyle(color: Colors.white54)),
                      onTap: () {
                        Navigator.pop(context);
                        _connectToDevice(device);
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _connectToDevice(BluetoothDevice device) async {
    setState(() => isConnecting = true);
    try {
      connection = await BluetoothConnection.toAddress(device.address);
      setState(() {
        connectedDevice = device;
        isConnecting = false;
      });
      _showTopNotification("Conectado exitosamente a ${device.name}", Icons.check_circle_outline, Colors.greenAccent);

      connection!.input?.listen((Uint8List data) {
        String dataString = utf8.decode(data);
        _incomingBuffer += dataString;
        if (_incomingBuffer.contains('\n')) {
          List<String> lines = _incomingBuffer.split('\n');
          _incomingBuffer = lines.last;
          for (int i = 0; i < lines.length - 1; i++) {
            String line = lines[i].trim();
            if (line.startsWith("CNT:")) {
              setState(() {
                objectCount = int.tryParse(line.substring(4)) ?? objectCount;
              });
            }
          }
        }
      }).onDone(() {
        if (mounted) {
          setState(() {
            connection = null;
            connectedDevice = null;
            isRunning = false;
          });
          _showTopNotification("Módulo desconectado", Icons.link_off, Colors.blueGrey);
        }
      });
    } catch (e) {
      setState(() => isConnecting = false);
      _showTopNotification("Fallo al conectar", Icons.error_outline, Colors.redAccent);
    }
  }

  void _disconnect() async {
    await connection?.finish();
    if (mounted) {
      setState(() {
        connection = null;
        connectedDevice = null;
        isRunning = false;
      });
      _showTopNotification("Módulo desconectado", Icons.link_off, Colors.blueGrey);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        title: const Text('CONTROL DE CINTA \nTRANSPORTADORA', style: TextStyle(color: Colors.purple, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
        centerTitle: true,
        backgroundColor: const Color(0xFF16213E),
        elevation: 0,
      ),
      body: SingleChildScrollView(
          child: Column(
            children: [
            _buildHeader(),
            const SizedBox(height: 20),
            _buildMainCard(),
            const SizedBox(height: 25),
            _buildMotorSection(),
            const SizedBox(height: 20),
            _buildCounterSection(),
            const SizedBox(height: 20),
            _buildControlsSection(),
            const SizedBox(height: 30),
            const Text("UPEA - ROBÓTICA INDUSTRIAL", style: TextStyle(color: Colors.white24, fontSize: 12)),
            const Text("desarrollado by jhonJR", style: TextStyle(color: Colors.white10, fontSize: 10, fontStyle: FontStyle.italic)),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: Color(0xFF16213E),
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(30), bottomRight: Radius.circular(30)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isConnected ? "SISTEMA CONECTADO" : (isConnecting ? "CONECTANDO..." : "SIN CONEXIÓN"),
                style: TextStyle(
                  color: isConnected ? Colors.greenAccent : (isConnecting ? Colors.amberAccent : Colors.redAccent),
                  fontWeight: FontWeight.bold,
                  fontSize: 16
                ),
              ),
              Text(
                isConnected ? connectedDevice?.name ?? "Módulo HC" : "Vincule su dispositivo",
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
            ],
          ),
          ElevatedButton(
            onPressed: isConnecting ? null : (isConnected ? _disconnect : _showDeviceList),
            style: ElevatedButton.styleFrom(
              backgroundColor: isConnected ? Colors.redAccent : Colors.blueAccent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(isConnected ? "DESCONECTAR" : "CONECTAR"),
          ),
        ],
      ),
    );
  }

  Widget _buildMainCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0F3460).withOpacity(0.5),
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Image.asset(
            'assets/icon/upea_logo.png',
            height: 150,
          ),
          const SizedBox(height: 15),
          const Text("INGENIERÍA DE SISTEMAS", style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold, letterSpacing: 2)),
          const Text("GESTIÓN 2026", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 5),
          const Text("INTEGRANTES:", style: TextStyle(color: Colors.orange, fontSize: 14, fontWeight: FontWeight.bold)),
          const Text("JHONATAN RAMOS COLLQUEHUANCA", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
          const Text("JHOSSELIN DORIS MENDOZA CALLISAYA", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
          const Text("LIMBERT SEGOBIA MENDOZA", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
          const Text("WILMER VARGAS CADENA", style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))
        ],
      ),
    );
  }

  Widget _buildMotorSection() {
    return Opacity(
      opacity: isConnected ? 1.0 : 0.4,
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Container(width: 140, height: 140, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white10, width: 6))),
              TweenAnimationBuilder(
                tween: Tween<double>(begin: 0, end: isRunning ? 1000 : 0),
                duration: Duration(seconds: isRunning ? (300 - speed.toInt()).clamp(1, 300) : 10000),
                builder: (context, double value, child) {
                  return Transform.rotate(
                    angle: isClockwise ? value : -value,
                    child: Icon(Icons.settings_suggest, size: 90, color: isRunning ? Colors.blueAccent : Colors.white24),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(isRunning ? "MOTOR ACTIVO" : "MOTOR DETENIDO", style: TextStyle(color: isRunning ? Colors.blueAccent : Colors.white24, fontWeight: FontWeight.w900, letterSpacing: 1)),
        ],
      ),
    );
  }

  Widget _buildCounterSection() {
    return Opacity(
      opacity: isConnected ? 1.0 : 0.4,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.blueAccent.withOpacity(0.3))),
        child: Row(
          children: [
            const Icon(Icons.sensors, color: Colors.blueAccent, size: 30),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("CONTEO DE OBJETOS", style: TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.bold)),
                  Text("$objectCount", style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white24), 
              onPressed: isConnected ? () { setState(() => objectCount = 0); _sendMessage("RST_CNT"); } : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlsSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          _buildSpeedSlider(),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(child: _dirBtn("HORARIO", Icons.rotate_right, isClockwise, () { setState(() => isClockwise = true); if (isRunning) _updateMotor(); })),
              const SizedBox(width: 10),
              Expanded(child: _dirBtn("ANTI-HORARIO", Icons.rotate_left, !isClockwise, () { setState(() => isClockwise = false); if (isRunning) _updateMotor(); })),
            ],
          ),
          const SizedBox(height: 20),
          _buildPowerButton(),
        ],
      ),
    );
  }

  Widget _buildSpeedSlider() {
    return Opacity(
      opacity: isConnected ? 1.0 : 0.4,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
        decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(15)),
        child: Row(
          children: [
            const Text("VELOCIDAD", style: TextStyle(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.bold)),
            Expanded(
              child: Slider(
                value: speed,
                min: 0, max: 255,
                onChanged: isConnected ? (v) { setState(() => speed = v); if (isRunning) _updateMotor(); } : null,
              ),
            ),
            Column(
              children: [
                Text("${((speed / 255) * 100).toInt()}%", style: const TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold, fontSize: 16)),
                Text("PWM: ${speed.toInt()}", style: const TextStyle(color: Colors.white38, fontSize: 8)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dirBtn(String label, IconData icon, bool active, VoidCallback tap) {
    return Opacity(
      opacity: isConnected ? 1.0 : 0.4,
      child: GestureDetector(
        onTap: isConnected ? tap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: active ? Colors.blueAccent.withOpacity(0.2) : Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: active ? Colors.blueAccent : Colors.white10),
          ),
          child: Column(
            children: [
              Icon(icon, color: active ? Colors.blueAccent : Colors.white24),
              Text(label, style: TextStyle(color: active ? Colors.white : Colors.white24, fontSize: 9, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPowerButton() {
    return Opacity(
      opacity: isConnected ? 1.0 : 0.4,
      child: GestureDetector(
        onTap: isConnected ? () { setState(() => isRunning = !isRunning); _updateMotor(); } : null,
        child: Container(
          height: 70,
          width: double.infinity,
          decoration: BoxDecoration(
            color: isRunning ? Colors.redAccent.withOpacity(0.2) : Colors.greenAccent.withOpacity(0.2),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: isRunning ? Colors.redAccent : Colors.greenAccent, width: 2),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(isRunning ? Icons.stop_circle : Icons.play_circle, color: isRunning ? Colors.redAccent : Colors.greenAccent, size: 30),
              const SizedBox(width: 10),
              Text(isRunning ? "DETENER" : "INICIAR", style: TextStyle(color: isRunning ? Colors.redAccent : Colors.greenAccent, fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}
