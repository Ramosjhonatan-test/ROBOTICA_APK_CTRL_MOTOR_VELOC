import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:permission_handler/permission_handler.dart';

class BluetoothPage extends StatefulWidget {
  const BluetoothPage({super.key});

  @override
  State<BluetoothPage> createState() => _BluetoothPageState();
}

class _BluetoothPageState extends State<BluetoothPage> {
  BluetoothConnection? connection;
  BluetoothDevice? connectedDevice;
  bool isConnecting = false;
  bool isScanning = false;
  List<BluetoothDevice> discoveryDevices = [];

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
      connection!.output.add(Uint8List.fromList(utf8.encode("$text\r\n")));
      await connection!.output.allSent;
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
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            padding: const EdgeInsets.all(25),
            height: MediaQuery.of(context).size.height * 0.7,
            child: Column(
              children: [
                Container(width: 50, height: 5, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10))),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("VINCULAR MÓDULO", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    if (isScanning)
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.blueAccent))
                    else
                      IconButton(
                        icon: const Icon(Icons.refresh, color: Colors.blueAccent),
                        onPressed: () {
                          setModalState(() => isScanning = true);
                          _startDiscovery(setModalState);
                        },
                      ),
                  ],
                ),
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
                          title: Text(device.name ?? "Dispositivo desconocido", style: const TextStyle(color: Colors.white)),
                          subtitle: Text(device.address, style: const TextStyle(color: Colors.white54)),
                          onTap: () {
                            FlutterBluetoothSerial.instance.cancelDiscovery();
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
          );
        },
      ),
    );
  }

  void _startDiscovery(StateSetter setModalState) {
    discoveryDevices.clear();
    FlutterBluetoothSerial.instance.getBondedDevices().then((bonded) {
      setModalState(() {
        discoveryDevices.addAll(bonded);
      });
    });

    FlutterBluetoothSerial.instance.startDiscovery().listen((r) {
      setModalState(() {
        final existingIndex = discoveryDevices.indexWhere((element) => element.address == r.device.address);
        if (existingIndex >= 0) {
          discoveryDevices[existingIndex] = r.device;
        } else {
          discoveryDevices.add(r.device);
        }
      });
    }).onDone(() {
      setModalState(() {
        isScanning = false;
      });
    });
  }

  void _disconnect() async {
    await connection?.finish();
    if (mounted) {
      setState(() {
        connection = null;
        connectedDevice = null;
      });
      _showTopNotification("Módulo desconectado", Icons.link_off, Colors.blueGrey);
    }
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
      }).onDone(() {
        if (mounted) {
          setState(() {
            connection = null;
            connectedDevice = null;
          });
          _showTopNotification("Conexión perdida con el módulo", Icons.warning_amber_rounded, Colors.redAccent);
        }
      });

    } catch (e) {
      setState(() => isConnecting = false);
      _showTopNotification("Fallo al intentar conectar con el módulo", Icons.error_outline, Colors.redAccent);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      appBar: AppBar(
        title: const Text('CONTROL INDUSTRIAL', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2)),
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
            const SizedBox(height: 30),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    const Text("SISTEMA DE ILUMINACIÓN", style: TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
                    const SizedBox(width: 10),
                    if (!isConnected)
                      const Icon(Icons.lock_outline, color: Colors.white24, size: 16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 15),
            _buildControlGrid(),
            const SizedBox(height: 40),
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
                isConnected ? "MÓDULO CONECTADO" : (isConnecting ? "CONECTANDO..." : "SIN CONEXIÓN"),
                style: TextStyle(color: isConnected ? Colors.greenAccent : (isConnecting ? Colors.amberAccent : Colors.redAccent), fontWeight: FontWeight.bold, fontSize: 16),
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
          Image.network(
            'https://blogger.googleusercontent.com/img/b/R29vZ2xl/AVvXsEj_9k7mebjgTieamJK9pS8FTVfGDH_UamA8maJnxf6I7Ommvd6odNXCqk9K9ZM_yf8gyWNew-7wI1yxJHKesK2Uy1RPtI_F4DtcRSqPPJXe-UzaJRMDFLPBLcxxWj053ps3M6HTUZbSpnYUTWdfWyFBzSH6V_G_jDaagcR3ELdO1aF2811TjnwhKBBJp_k/s16000-rw/logo-escudo-la-upea-2026-reyqui.png',
            height: 180,
          ),
          const SizedBox(height: 20),
          const Text(
            "INGENIERÍA DE SISTEMAS",
            style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold, letterSpacing: 2),
          ),
          const SizedBox(height: 5),
          const Text(
            "GESTIÓN 2026",
            style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const Text(
            "INTEGRANTES:",
            style: TextStyle(color: Colors.orange, fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          const Text(
            "JHONATAN RAMOS COLLQUEHUANCA",
            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold,),
          ),
          const Text(
            "JHOSSELIN DORIS MENDOZA CALLISAYA",
            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const Text(
            "LIMBERT SEGOBIA MENDOZA",
            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const Text(
            "WILMER VARGAS CADENA",
            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildControlGrid() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _ledButton("ROJO", "R", "r", Colors.red),
          _ledButton("AMARILLO", "Y", "y", Colors.amber),
          _ledButton("VERDE", "G", "g", Colors.green),
        ],
      ),
    );
  }

  Widget _ledButton(String label, String onCmd, String offCmd, Color color) {
    bool isOn = false;
    return StatefulBuilder(
      builder: (context, setStateBtn) {
        return Column(
          children: [
            Opacity(
              opacity: isConnected ? 1.0 : 0.3,
              child: GestureDetector(
                onTap: isConnected ? () {
                  _sendMessage(isOn ? offCmd : onCmd);
                  setStateBtn(() => isOn = !isOn);
                } : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: (isConnected && isOn) ? color : color.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isConnected ? color.withOpacity(0.5) : Colors.white10, 
                      width: 2
                    ),
                    boxShadow: (isConnected && isOn) 
                      ? [BoxShadow(color: color.withOpacity(0.4), blurRadius: 15, spreadRadius: 2)] 
                      : [],
                  ),
                  child: Icon(
                    isConnected ? Icons.power_settings_new : Icons.lock_outline, 
                    color: (isConnected && isOn) ? Colors.white : (isConnected ? color : Colors.white24), 
                    size: 30
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              label, 
              style: TextStyle(
                color: isConnected ? color : Colors.white24, 
                fontSize: 11, 
                fontWeight: FontWeight.bold
              )
            ),
          ],
        );
      },
    );
  }
}
