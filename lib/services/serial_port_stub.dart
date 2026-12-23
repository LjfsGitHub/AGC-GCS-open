// Stub file for serial port on Web (not supported)
import 'dart:typed_data';

class SerialPort {
  SerialPort(String name);
  bool get isOpen => false;
  void open({required SerialPortMode mode}) {}
  void close() {}
  void flush([int buffers = SerialPortBuffer.both]) {}
  int write(Uint8List data) => 0;
  SerialPortConfig get config => SerialPortConfig();
  set config(SerialPortConfig config) {}
  static List<String> get availablePorts => [];
}

enum SerialPortMode {
  read,
  write,
  readWrite,
}

abstract class SerialPortXonXoff {
  static const int disabled = 0;
}

abstract class SerialPortFlowControl {
  static const int none = 0;
}

abstract class SerialPortBuffer {
  static const int both = 3;
}

class SerialPortConfig {
  int baudRate = 9600;
  int bits = 8;
  int stopBits = 1;
  SerialPortParity parity = SerialPortParity.none;
  SerialPortRts rts = SerialPortRts.on;
  SerialPortDtr dtr = SerialPortDtr.on;
  int xonXoff = SerialPortXonXoff.disabled;
  void setFlowControl(int value) {}
}

enum SerialPortParity {
  none,
  odd,
  even,
  mark,
  space,
}

enum SerialPortRts {
  on,
  off,
}

enum SerialPortDtr {
  on,
  off,
}

class SerialPortReader {
  SerialPortReader(SerialPort port);
  Stream<Uint8List> get stream => const Stream.empty();
  void close() {}
}
