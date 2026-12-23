#ifndef PARSEDRADIOPACKET_H
#define PARSEDRADIOPACKET_H

#include <vector>
#include <cstdint>

class ParsedRadioPacket {
public:
    std::vector<uint8_t> data;
    
    ParsedRadioPacket() = default;
    ParsedRadioPacket(const std::vector<uint8_t>& packetData) : data(packetData) {}
};

#endif /* PARSEDRADIOPACKET_H */
