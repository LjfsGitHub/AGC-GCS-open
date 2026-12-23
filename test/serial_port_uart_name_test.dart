import 'package:agc_flutter/services/serial_port_name_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uarts.txt 硬件名与 SERIAL 编号不一致', () {
    final service = SerialPortNameService();
    service.applyUartsTxt('''
UARTV1
SERIAL0 OTG1 TX= 1 RX= 2
SERIAL1 UART2 TX*= 581 RX*= 0
SERIAL2 UART3 TX*= 10 RX*= 0
SERIAL3 GPS1 TX= 1 RX= 2
SERIAL4 GPS2 TX= 0 RX= 0
SERIAL5 UART6 TX= 0 RX= 0
SERIAL6 UART8 TX= 0 RX= 0
''');
    expect(service.getHardwarePortName(1, const {}), 'UART2');
    expect(service.getHardwarePortName(2, const {}), 'UART3');
    expect(service.getHardwarePortName(3, const {}), 'GPS1');
    expect(service.getHardwarePortName(4, const {}), 'GPS2');
    expect(service.getHardwarePortName(5, const {}), 'UART6');
    expect(service.getHardwarePortName(6, const {}), 'UART8');
    expect(service.getHardwarePortName(7, const {}), 'UART7');
  });

  test('口名只出现在行尾括号时也能解析', () {
    final service = SerialPortNameService();
    service.applyUartsTxt(
      'SERIAL3 TX= 1929 RX= 62622 TXBD= 65 RXBD= 2135 connected (GPS1)\n',
    );
    expect(service.getHardwarePortName(3, const {}), 'GPS1');
  });
}
