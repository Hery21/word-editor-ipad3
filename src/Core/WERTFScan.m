// Plain C in a .m file, so both Makefiles pick it up. See WERTFScan.h.
#include "WERTFScan.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

// The tables read better laid out by hand.
// clang-format off

/// Code pages 874 and 1250 to 1258, bytes 0x80 to 0xFF; 0xFFFD where a byte means nothing.
static const struct {
    int codePage;
    uint16_t high[128];
} kCodePages[] = {
    {874,
     {
          0x20AC, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0x2026, 0xFFFD, 0xFFFD,
          0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
          0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
          0x00A0, 0x0E01, 0x0E02, 0x0E03, 0x0E04, 0x0E05, 0x0E06, 0x0E07,
          0x0E08, 0x0E09, 0x0E0A, 0x0E0B, 0x0E0C, 0x0E0D, 0x0E0E, 0x0E0F,
          0x0E10, 0x0E11, 0x0E12, 0x0E13, 0x0E14, 0x0E15, 0x0E16, 0x0E17,
          0x0E18, 0x0E19, 0x0E1A, 0x0E1B, 0x0E1C, 0x0E1D, 0x0E1E, 0x0E1F,
          0x0E20, 0x0E21, 0x0E22, 0x0E23, 0x0E24, 0x0E25, 0x0E26, 0x0E27,
          0x0E28, 0x0E29, 0x0E2A, 0x0E2B, 0x0E2C, 0x0E2D, 0x0E2E, 0x0E2F,
          0x0E30, 0x0E31, 0x0E32, 0x0E33, 0x0E34, 0x0E35, 0x0E36, 0x0E37,
          0x0E38, 0x0E39, 0x0E3A, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0x0E3F,
          0x0E40, 0x0E41, 0x0E42, 0x0E43, 0x0E44, 0x0E45, 0x0E46, 0x0E47,
          0x0E48, 0x0E49, 0x0E4A, 0x0E4B, 0x0E4C, 0x0E4D, 0x0E4E, 0x0E4F,
          0x0E50, 0x0E51, 0x0E52, 0x0E53, 0x0E54, 0x0E55, 0x0E56, 0x0E57,
          0x0E58, 0x0E59, 0x0E5A, 0x0E5B, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
     }},
    {1250,
     {
          0x20AC, 0xFFFD, 0x201A, 0xFFFD, 0x201E, 0x2026, 0x2020, 0x2021,
          0xFFFD, 0x2030, 0x0160, 0x2039, 0x015A, 0x0164, 0x017D, 0x0179,
          0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0xFFFD, 0x2122, 0x0161, 0x203A, 0x015B, 0x0165, 0x017E, 0x017A,
          0x00A0, 0x02C7, 0x02D8, 0x0141, 0x00A4, 0x0104, 0x00A6, 0x00A7,
          0x00A8, 0x00A9, 0x015E, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x017B,
          0x00B0, 0x00B1, 0x02DB, 0x0142, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
          0x00B8, 0x0105, 0x015F, 0x00BB, 0x013D, 0x02DD, 0x013E, 0x017C,
          0x0154, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x0139, 0x0106, 0x00C7,
          0x010C, 0x00C9, 0x0118, 0x00CB, 0x011A, 0x00CD, 0x00CE, 0x010E,
          0x0110, 0x0143, 0x0147, 0x00D3, 0x00D4, 0x0150, 0x00D6, 0x00D7,
          0x0158, 0x016E, 0x00DA, 0x0170, 0x00DC, 0x00DD, 0x0162, 0x00DF,
          0x0155, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x013A, 0x0107, 0x00E7,
          0x010D, 0x00E9, 0x0119, 0x00EB, 0x011B, 0x00ED, 0x00EE, 0x010F,
          0x0111, 0x0144, 0x0148, 0x00F3, 0x00F4, 0x0151, 0x00F6, 0x00F7,
          0x0159, 0x016F, 0x00FA, 0x0171, 0x00FC, 0x00FD, 0x0163, 0x02D9,
     }},
    {1251,
     {
          0x0402, 0x0403, 0x201A, 0x0453, 0x201E, 0x2026, 0x2020, 0x2021,
          0x20AC, 0x2030, 0x0409, 0x2039, 0x040A, 0x040C, 0x040B, 0x040F,
          0x0452, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0xFFFD, 0x2122, 0x0459, 0x203A, 0x045A, 0x045C, 0x045B, 0x045F,
          0x00A0, 0x040E, 0x045E, 0x0408, 0x00A4, 0x0490, 0x00A6, 0x00A7,
          0x0401, 0x00A9, 0x0404, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x0407,
          0x00B0, 0x00B1, 0x0406, 0x0456, 0x0491, 0x00B5, 0x00B6, 0x00B7,
          0x0451, 0x2116, 0x0454, 0x00BB, 0x0458, 0x0405, 0x0455, 0x0457,
          0x0410, 0x0411, 0x0412, 0x0413, 0x0414, 0x0415, 0x0416, 0x0417,
          0x0418, 0x0419, 0x041A, 0x041B, 0x041C, 0x041D, 0x041E, 0x041F,
          0x0420, 0x0421, 0x0422, 0x0423, 0x0424, 0x0425, 0x0426, 0x0427,
          0x0428, 0x0429, 0x042A, 0x042B, 0x042C, 0x042D, 0x042E, 0x042F,
          0x0430, 0x0431, 0x0432, 0x0433, 0x0434, 0x0435, 0x0436, 0x0437,
          0x0438, 0x0439, 0x043A, 0x043B, 0x043C, 0x043D, 0x043E, 0x043F,
          0x0440, 0x0441, 0x0442, 0x0443, 0x0444, 0x0445, 0x0446, 0x0447,
          0x0448, 0x0449, 0x044A, 0x044B, 0x044C, 0x044D, 0x044E, 0x044F,
     }},
    {1252,
     {
          0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
          0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0x017D, 0xFFFD,
          0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0x017E, 0x0178,
          0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
          0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
          0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
          0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
          0x00C0, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7,
          0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF,
          0x00D0, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x00D7,
          0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x00DD, 0x00DE, 0x00DF,
          0x00E0, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x00E7,
          0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF,
          0x00F0, 0x00F1, 0x00F2, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x00F7,
          0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x00FD, 0x00FE, 0x00FF,
     }},
    {1253,
     {
          0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
          0xFFFD, 0x2030, 0xFFFD, 0x2039, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
          0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0xFFFD, 0x2122, 0xFFFD, 0x203A, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
          0x00A0, 0x0385, 0x0386, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
          0x00A8, 0x00A9, 0xFFFD, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x2015,
          0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x0384, 0x00B5, 0x00B6, 0x00B7,
          0x0388, 0x0389, 0x038A, 0x00BB, 0x038C, 0x00BD, 0x038E, 0x038F,
          0x0390, 0x0391, 0x0392, 0x0393, 0x0394, 0x0395, 0x0396, 0x0397,
          0x0398, 0x0399, 0x039A, 0x039B, 0x039C, 0x039D, 0x039E, 0x039F,
          0x03A0, 0x03A1, 0xFFFD, 0x03A3, 0x03A4, 0x03A5, 0x03A6, 0x03A7,
          0x03A8, 0x03A9, 0x03AA, 0x03AB, 0x03AC, 0x03AD, 0x03AE, 0x03AF,
          0x03B0, 0x03B1, 0x03B2, 0x03B3, 0x03B4, 0x03B5, 0x03B6, 0x03B7,
          0x03B8, 0x03B9, 0x03BA, 0x03BB, 0x03BC, 0x03BD, 0x03BE, 0x03BF,
          0x03C0, 0x03C1, 0x03C2, 0x03C3, 0x03C4, 0x03C5, 0x03C6, 0x03C7,
          0x03C8, 0x03C9, 0x03CA, 0x03CB, 0x03CC, 0x03CD, 0x03CE, 0xFFFD,
     }},
    {1254,
     {
          0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
          0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0xFFFD, 0xFFFD, 0xFFFD,
          0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0xFFFD, 0x0178,
          0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
          0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
          0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
          0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
          0x00C0, 0x00C1, 0x00C2, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7,
          0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x00CC, 0x00CD, 0x00CE, 0x00CF,
          0x011E, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5, 0x00D6, 0x00D7,
          0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x0130, 0x015E, 0x00DF,
          0x00E0, 0x00E1, 0x00E2, 0x00E3, 0x00E4, 0x00E5, 0x00E6, 0x00E7,
          0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x00EC, 0x00ED, 0x00EE, 0x00EF,
          0x011F, 0x00F1, 0x00F2, 0x00F3, 0x00F4, 0x00F5, 0x00F6, 0x00F7,
          0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x0131, 0x015F, 0x00FF,
     }},
    {1255,
     {
          0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
          0x02C6, 0x2030, 0xFFFD, 0x2039, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
          0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0x02DC, 0x2122, 0xFFFD, 0x203A, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
          0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x20AA, 0x00A5, 0x00A6, 0x00A7,
          0x00A8, 0x00A9, 0x00D7, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
          0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
          0x00B8, 0x00B9, 0x00F7, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
          0x05B0, 0x05B1, 0x05B2, 0x05B3, 0x05B4, 0x05B5, 0x05B6, 0x05B7,
          0x05B8, 0x05B9, 0xFFFD, 0x05BB, 0x05BC, 0x05BD, 0x05BE, 0x05BF,
          0x05C0, 0x05C1, 0x05C2, 0x05C3, 0x05F0, 0x05F1, 0x05F2, 0x05F3,
          0x05F4, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD, 0xFFFD,
          0x05D0, 0x05D1, 0x05D2, 0x05D3, 0x05D4, 0x05D5, 0x05D6, 0x05D7,
          0x05D8, 0x05D9, 0x05DA, 0x05DB, 0x05DC, 0x05DD, 0x05DE, 0x05DF,
          0x05E0, 0x05E1, 0x05E2, 0x05E3, 0x05E4, 0x05E5, 0x05E6, 0x05E7,
          0x05E8, 0x05E9, 0x05EA, 0xFFFD, 0xFFFD, 0x200E, 0x200F, 0xFFFD,
     }},
    {1256,
     {
          0x20AC, 0x067E, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
          0x02C6, 0x2030, 0x0679, 0x2039, 0x0152, 0x0686, 0x0698, 0x0688,
          0x06AF, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0x06A9, 0x2122, 0x0691, 0x203A, 0x0153, 0x200C, 0x200D, 0x06BA,
          0x00A0, 0x060C, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
          0x00A8, 0x00A9, 0x06BE, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
          0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
          0x00B8, 0x00B9, 0x061B, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x061F,
          0x06C1, 0x0621, 0x0622, 0x0623, 0x0624, 0x0625, 0x0626, 0x0627,
          0x0628, 0x0629, 0x062A, 0x062B, 0x062C, 0x062D, 0x062E, 0x062F,
          0x0630, 0x0631, 0x0632, 0x0633, 0x0634, 0x0635, 0x0636, 0x00D7,
          0x0637, 0x0638, 0x0639, 0x063A, 0x0640, 0x0641, 0x0642, 0x0643,
          0x00E0, 0x0644, 0x00E2, 0x0645, 0x0646, 0x0647, 0x0648, 0x00E7,
          0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x0649, 0x064A, 0x00EE, 0x00EF,
          0x064B, 0x064C, 0x064D, 0x064E, 0x00F4, 0x064F, 0x0650, 0x00F7,
          0x0651, 0x00F9, 0x0652, 0x00FB, 0x00FC, 0x200E, 0x200F, 0x06D2,
     }},
    {1257,
     {
          0x20AC, 0xFFFD, 0x201A, 0xFFFD, 0x201E, 0x2026, 0x2020, 0x2021,
          0xFFFD, 0x2030, 0xFFFD, 0x2039, 0xFFFD, 0x00A8, 0x02C7, 0x00B8,
          0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0xFFFD, 0x2122, 0xFFFD, 0x203A, 0xFFFD, 0x00AF, 0x02DB, 0xFFFD,
          0x00A0, 0xFFFD, 0x00A2, 0x00A3, 0x00A4, 0xFFFD, 0x00A6, 0x00A7,
          0x00D8, 0x00A9, 0x0156, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00C6,
          0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
          0x00F8, 0x00B9, 0x0157, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00E6,
          0x0104, 0x012E, 0x0100, 0x0106, 0x00C4, 0x00C5, 0x0118, 0x0112,
          0x010C, 0x00C9, 0x0179, 0x0116, 0x0122, 0x0136, 0x012A, 0x013B,
          0x0160, 0x0143, 0x0145, 0x00D3, 0x014C, 0x00D5, 0x00D6, 0x00D7,
          0x0172, 0x0141, 0x015A, 0x016A, 0x00DC, 0x017B, 0x017D, 0x00DF,
          0x0105, 0x012F, 0x0101, 0x0107, 0x00E4, 0x00E5, 0x0119, 0x0113,
          0x010D, 0x00E9, 0x017A, 0x0117, 0x0123, 0x0137, 0x012B, 0x013C,
          0x0161, 0x0144, 0x0146, 0x00F3, 0x014D, 0x00F5, 0x00F6, 0x00F7,
          0x0173, 0x0142, 0x015B, 0x016B, 0x00FC, 0x017C, 0x017E, 0x02D9,
     }},
    {1258,
     {
          0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
          0x02C6, 0x2030, 0xFFFD, 0x2039, 0x0152, 0xFFFD, 0xFFFD, 0xFFFD,
          0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
          0x02DC, 0x2122, 0xFFFD, 0x203A, 0x0153, 0xFFFD, 0xFFFD, 0x0178,
          0x00A0, 0x00A1, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7,
          0x00A8, 0x00A9, 0x00AA, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF,
          0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
          0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
          0x00C0, 0x00C1, 0x00C2, 0x0102, 0x00C4, 0x00C5, 0x00C6, 0x00C7,
          0x00C8, 0x00C9, 0x00CA, 0x00CB, 0x0300, 0x00CD, 0x00CE, 0x00CF,
          0x0110, 0x00D1, 0x0309, 0x00D3, 0x00D4, 0x01A0, 0x00D6, 0x00D7,
          0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x01AF, 0x0303, 0x00DF,
          0x00E0, 0x00E1, 0x00E2, 0x0103, 0x00E4, 0x00E5, 0x00E6, 0x00E7,
          0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x0301, 0x00ED, 0x00EE, 0x00EF,
          0x0111, 0x00F1, 0x0323, 0x00F3, 0x00F4, 0x01A1, 0x00F6, 0x00F7,
          0x00F8, 0x00F9, 0x00FA, 0x00FB, 0x00FC, 0x01B0, 0x20AB, 0x00FF,
     }},
};

typedef enum {
    W_aftncn,
    W_aftnsep,
    W_aftnsepc,
    W_annotation,
    W_ansi,
    W_ansicpg,
    W_atnauthor,
    W_atndate,
    W_atnicn,
    W_atnid,
    W_atnparent,
    W_atnref,
    W_atrfend,
    W_atrfstart,
    W_author,
    W_b,
    W_background,
    W_bin,
    W_bkmkend,
    W_bkmkstart,
    W_blue,
    W_bullet,
    W_cb,
    W_cell,
    W_cellx,
    W_cf,
    W_chcbpat,
    W_chftn,
    W_clmgf,
    W_clmrg,
    W_clvmgf,
    W_clvmrg,
    W_colorschememapping,
    W_colortbl,
    W_cols,
    W_datastore,
    W_deff,
    W_deleted,
    W_dibitmap,
    W_dn,
    W_do,
    W_docvar,
    W_emdash,
    W_emfblip,
    W_emspace,
    W_endash,
    W_enspace,
    W_f,
    W_falt,
    W_fcharset,
    W_fi,
    W_field,
    W_filetbl,
    W_fldinst,
    W_fldrslt,
    W_fname,
    W_fonttbl,
    W_footer,
    W_footerf,
    W_footerl,
    W_footerr,
    W_footnote,
    W_fs,
    W_ftnalt,
    W_ftncn,
    W_ftnsep,
    W_ftnsepc,
    W_generator,
    W_green,
    W_header,
    W_headerf,
    W_headerl,
    W_headerr,
    W_highlight,
    W_i,
    W_info,
    W_intbl,
    W_jpegblip,
    W_latentstyles,
    W_ldblquote,
    W_li,
    W_lin,
    W_line,
    W_listoverridetable,
    W_listtable,
    W_listtext,
    W_lquote,
    W_ltrmark,
    W_mac,
    W_macpict,
    W_mmathPr,
    W_nestcell,
    W_nestrow,
    W_nonesttables,
    W_nonshppict,
    W_nosupersub,
    W_objdata,
    W_object,
    W_outlinelevel,
    W_page,
    W_pagebb,
    W_panose,
    W_par,
    W_pard,
    W_pc,
    W_pca,
    W_pgdsctbl,
    W_pich,
    W_pichgoal,
    W_picscalex,
    W_picscaley,
    W_pict,
    W_picw,
    W_picwgoal,
    W_plain,
    W_pmmetafile,
    W_pn,
    W_pngblip,
    W_pntext,
    W_private,
    W_qc,
    W_qd,
    W_qj,
    W_ql,
    W_qmspace,
    W_qr,
    W_rdblquote,
    W_red,
    W_result,
    W_revised,
    W_revtbl,
    W_row,
    W_rquote,
    W_rsidtbl,
    W_rtlmark,
    W_s,
    W_sect,
    W_shp,
    W_shppict,
    W_shprslt,
    W_strike,
    W_striked,
    W_stylesheet,
    W_sub,
    W_super,
    W_tab,
    W_tc,
    W_template,
    W_themedata,
    W_trowd,
    W_txe,
    W_u,
    W_uc,
    W_ul,
    W_uld,
    W_uldash,
    W_uldashd,
    W_uldashdd,
    W_uldb,
    W_ulhwave,
    W_ulldash,
    W_ulnone,
    W_ulth,
    W_ulthd,
    W_ulthdash,
    W_ulthdashd,
    W_ulthdashdd,
    W_ulthldash,
    W_ululdbwave,
    W_ulw,
    W_ulwave,
    W_up,
    W_userprops,
    W_v,
    W_wbitmap,
    W_wgrffmtfilter,
    W_wmetafile,
    W_xe,
    W_xmlnstbl,
    W_zwbo,
    W_zwj,
    W_zwnj,
    W_unknown
} Word;

typedef struct {
    const char *name;
    Word word;
} WordEntry;

// Sorted, for bsearch.
static const WordEntry kWords[] = {
    {"aftncn", W_aftncn},
    {"aftnsep", W_aftnsep},
    {"aftnsepc", W_aftnsepc},
    {"annotation", W_annotation},
    {"ansi", W_ansi},
    {"ansicpg", W_ansicpg},
    {"atnauthor", W_atnauthor},
    {"atndate", W_atndate},
    {"atnicn", W_atnicn},
    {"atnid", W_atnid},
    {"atnparent", W_atnparent},
    {"atnref", W_atnref},
    {"atrfend", W_atrfend},
    {"atrfstart", W_atrfstart},
    {"author", W_author},
    {"b", W_b},
    {"background", W_background},
    {"bin", W_bin},
    {"bkmkend", W_bkmkend},
    {"bkmkstart", W_bkmkstart},
    {"blue", W_blue},
    {"bullet", W_bullet},
    {"cb", W_cb},
    {"cell", W_cell},
    {"cellx", W_cellx},
    {"cf", W_cf},
    {"chcbpat", W_chcbpat},
    {"chftn", W_chftn},
    {"clmgf", W_clmgf},
    {"clmrg", W_clmrg},
    {"clvmgf", W_clvmgf},
    {"clvmrg", W_clvmrg},
    {"colorschememapping", W_colorschememapping},
    {"colortbl", W_colortbl},
    {"cols", W_cols},
    {"datastore", W_datastore},
    {"deff", W_deff},
    {"deleted", W_deleted},
    {"dibitmap", W_dibitmap},
    {"dn", W_dn},
    {"do", W_do},
    {"docvar", W_docvar},
    {"emdash", W_emdash},
    {"emfblip", W_emfblip},
    {"emspace", W_emspace},
    {"endash", W_endash},
    {"enspace", W_enspace},
    {"f", W_f},
    {"falt", W_falt},
    {"fcharset", W_fcharset},
    {"fi", W_fi},
    {"field", W_field},
    {"filetbl", W_filetbl},
    {"fldinst", W_fldinst},
    {"fldrslt", W_fldrslt},
    {"fname", W_fname},
    {"fonttbl", W_fonttbl},
    {"footer", W_footer},
    {"footerf", W_footerf},
    {"footerl", W_footerl},
    {"footerr", W_footerr},
    {"footnote", W_footnote},
    {"fs", W_fs},
    {"ftnalt", W_ftnalt},
    {"ftncn", W_ftncn},
    {"ftnsep", W_ftnsep},
    {"ftnsepc", W_ftnsepc},
    {"generator", W_generator},
    {"green", W_green},
    {"header", W_header},
    {"headerf", W_headerf},
    {"headerl", W_headerl},
    {"headerr", W_headerr},
    {"highlight", W_highlight},
    {"i", W_i},
    {"info", W_info},
    {"intbl", W_intbl},
    {"jpegblip", W_jpegblip},
    {"latentstyles", W_latentstyles},
    {"ldblquote", W_ldblquote},
    {"li", W_li},
    {"lin", W_lin},
    {"line", W_line},
    {"listoverridetable", W_listoverridetable},
    {"listtable", W_listtable},
    {"listtext", W_listtext},
    {"lquote", W_lquote},
    {"ltrmark", W_ltrmark},
    {"mac", W_mac},
    {"macpict", W_macpict},
    {"mmathPr", W_mmathPr},
    {"nestcell", W_nestcell},
    {"nestrow", W_nestrow},
    {"nonesttables", W_nonesttables},
    {"nonshppict", W_nonshppict},
    {"nosupersub", W_nosupersub},
    {"objdata", W_objdata},
    {"object", W_object},
    {"outlinelevel", W_outlinelevel},
    {"page", W_page},
    {"pagebb", W_pagebb},
    {"panose", W_panose},
    {"par", W_par},
    {"pard", W_pard},
    {"pc", W_pc},
    {"pca", W_pca},
    {"pgdsctbl", W_pgdsctbl},
    {"pich", W_pich},
    {"pichgoal", W_pichgoal},
    {"picscalex", W_picscalex},
    {"picscaley", W_picscaley},
    {"pict", W_pict},
    {"picw", W_picw},
    {"picwgoal", W_picwgoal},
    {"plain", W_plain},
    {"pmmetafile", W_pmmetafile},
    {"pn", W_pn},
    {"pngblip", W_pngblip},
    {"pntext", W_pntext},
    {"private", W_private},
    {"qc", W_qc},
    {"qd", W_qd},
    {"qj", W_qj},
    {"ql", W_ql},
    {"qmspace", W_qmspace},
    {"qr", W_qr},
    {"rdblquote", W_rdblquote},
    {"red", W_red},
    {"result", W_result},
    {"revised", W_revised},
    {"revtbl", W_revtbl},
    {"row", W_row},
    {"rquote", W_rquote},
    {"rsidtbl", W_rsidtbl},
    {"rtlmark", W_rtlmark},
    {"s", W_s},
    {"sect", W_sect},
    {"shp", W_shp},
    {"shppict", W_shppict},
    {"shprslt", W_shprslt},
    {"strike", W_strike},
    {"striked", W_striked},
    {"stylesheet", W_stylesheet},
    {"sub", W_sub},
    {"super", W_super},
    {"tab", W_tab},
    {"tc", W_tc},
    {"template", W_template},
    {"themedata", W_themedata},
    {"trowd", W_trowd},
    {"txe", W_txe},
    {"u", W_u},
    {"uc", W_uc},
    {"ul", W_ul},
    {"uld", W_uld},
    {"uldash", W_uldash},
    {"uldashd", W_uldashd},
    {"uldashdd", W_uldashdd},
    {"uldb", W_uldb},
    {"ulhwave", W_ulhwave},
    {"ulldash", W_ulldash},
    {"ulnone", W_ulnone},
    {"ulth", W_ulth},
    {"ulthd", W_ulthd},
    {"ulthdash", W_ulthdash},
    {"ulthdashd", W_ulthdashd},
    {"ulthdashdd", W_ulthdashdd},
    {"ulthldash", W_ulthldash},
    {"ululdbwave", W_ululdbwave},
    {"ulw", W_ulw},
    {"ulwave", W_ulwave},
    {"up", W_up},
    {"userprops", W_userprops},
    {"v", W_v},
    {"wbitmap", W_wbitmap},
    {"wgrffmtfilter", W_wgrffmtfilter},
    {"wmetafile", W_wmetafile},
    {"xe", W_xe},
    {"xmlnstbl", W_xmlnstbl},
    {"zwbo", W_zwbo},
    {"zwj", W_zwj},
    {"zwnj", W_zwnj},
};

// clang-format on

// ---- the scanner ----

enum { kMaxDepth = 200, kMaxFonts = 256, kMaxColors = 256, kMaxStyles = 256, kMaxEdges = 64,
       kMaxFields = 8, kNameLength = 48 };

typedef enum { DNormal = 0, DSkip, DFontTable, DColorTable, DStyleSheet, DPicture, DInstruction,
               DListText } Destination;

/// The look as written: indices into the tables, resolved only when text is handed over.
typedef struct {
    int bold, italic, underline, strike, vertAlign, halfPoints, color, highlight, font;
} Look;

typedef struct {
    int alignment, outline, style, leftIndent, firstIndent, inTable, pageBreakBefore;
} Para;

typedef struct {
    Destination destination;
    Look look;
    Para para;
    int hidden, deleted, uc;
} State;

typedef struct {
    int depth, resultDepth, link, instructionLength;
    char instruction[256];
} Field;

typedef struct {
    const WERTFHandler *h;
    State stack[kMaxDepth];
    int depth, excess, star, skip, failed;
    int codePage, defaultFont, lead;
    // font table
    int fontNumber[kMaxFonts], fontCodePage[kMaxFonts], fontAscii[kMaxFonts], fontCount, fontAt;
    char fontName[kMaxFonts][kNameLength];
    // colour table
    long colors[kMaxColors];
    int colorCount, red, green, blue, colorGiven;
    // style sheet
    int styleNumber[kMaxStyles], styleOutline[kMaxStyles], styleCount, styleAt;
    char styleName[kMaxStyles][kNameLength];
    // text not yet handed over, all with one look
    uint16_t *units;
    size_t count, capacity;
    Look bufferLook;
    // the paragraph so far
    int pending, listText, saidHidden, saidDeleted, saidRevised, saidCharacters, saidNested;
    int saidColumns;
    // a picture being read
    int pictureDepth, pictureFormat, pictureOther, goalWidth, goalHeight, scaleX, scaleY;
    int pixelWidth, pixelHeight, hexHigh;
    uint8_t *picture;
    size_t pictureLength, pictureCapacity;
    // a footnote or endnote, a header or footer
    int noteDepth, noteStarted, endnote, notePending;
    int partDepth, partPending;
    Field fields[kMaxFields];
    int fieldCount;
    // the row being defined
    int edges[kMaxEdges], edgeCount, merged;
} Scanner;

static State *Now(Scanner *s) {
    return &s->stack[s->depth];
}

static void DefaultLook(Look *look) {
    memset(look, 0, sizeof *look);
    look->halfPoints = 24;
    look->font = -1;
}

static void DefaultPara(Para *para) {
    memset(para, 0, sizeof *para);
    para->outline = -1;
}

static void Lost(Scanner *s, WERTFLoss loss) {
    if (s->h->lost)
        s->h->lost(s->h->context, loss);
}

static int FontIndex(Scanner *s, int number) {
    for (int i = 0; i < s->fontCount; i++)
        if (s->fontNumber[i] == number)
            return i;
    return -1;
}

/// The code page of text in the current font: -2 for a symbol font.
static int CurrentCodePage(Scanner *s) {
    int number = Now(s)->look.font >= 0 ? Now(s)->look.font : s->defaultFont;
    int i = FontIndex(s, number);
    if (i >= 0 && s->fontCodePage[i])
        return s->fontCodePage[i];
    return s->codePage;
}

static int CharsetCodePage(Scanner *s, int charset) {
    switch (charset) {
    case 0: return 1252;
    case 2: return -2;
    case 128: return 932;
    case 129: return 949;
    case 130: return 1361;
    case 134: return 936;
    case 136: return 950;
    case 161: return 1253;
    case 162: return 1254;
    case 163: return 1258;
    case 177: return 1255;
    case 178: return 1256;
    case 186: return 1257;
    case 204: return 1251;
    case 222: return 874;
    case 238: return 1250;
    default: return s->codePage;
    }
}

static int IsDoubleByte(int codePage) {
    return codePage == 932 || codePage == 936 || codePage == 949 || codePage == 950 ||
           codePage == 1361;
}

static int IsLeadByte(int codePage, uint8_t byte) {
    if (codePage == 932)
        return (byte >= 0x81 && byte <= 0x9F) || (byte >= 0xE0 && byte <= 0xFC);
    return byte >= 0x81 && byte <= 0xFE;
}

uint16_t WERTFCodePageCharacter(int codePage, uint8_t byte) {
    if (byte < 0x80)
        return byte;
    for (size_t i = 0; i < sizeof kCodePages / sizeof kCodePages[0]; i++)
        if (kCodePages[i].codePage == codePage)
            return kCodePages[i].high[byte - 0x80];
    return 0;
}

/// Symbol and Wingdings bullets, by the byte the font draws them with.
static uint16_t SymbolCharacter(uint8_t byte) {
    switch (byte) {
    case 0xB7: return 0x2022; // Symbol: bullet
    case 0xA7: return 0x25AA; // Wingdings: small square
    case 0xD8: return 0x27A2; // Wingdings: arrowhead
    case 0xFC: return 0x2713; // Wingdings: check mark
    case 0x76: return 0x2756; // Wingdings: diamond
    case 0x6E: return 0x25A0; // Wingdings: black square
    case 0x71: return 0x274F; // Wingdings: box
    default: return 0x2022;
    }
}

static int SameLook(const Look *a, const Look *b) {
    return memcmp(a, b, sizeof *a) == 0;
}

static void ResolveLook(Scanner *s, const Look *in, WERTFLook *out) {
    memset(out, 0, sizeof *out);
    out->bold = in->bold != 0;
    out->italic = in->italic != 0;
    out->underline = in->underline != 0;
    out->strike = in->strike != 0;
    out->vertAlign = in->vertAlign;
    out->halfPoints = in->halfPoints;
    out->color = in->color > 0 && in->color < s->colorCount ? s->colors[in->color] : -1;
    out->highlight =
        in->highlight > 0 && in->highlight < s->colorCount ? s->colors[in->highlight] : -1;
    int font = FontIndex(s, in->font >= 0 ? in->font : s->defaultFont);
    out->font = font >= 0 && s->fontAscii[font] && s->fontName[font][0] ? s->fontName[font] : NULL;
}

static void StartNote(Scanner *s) {
    if (s->noteDepth < 0 || s->noteStarted)
        return;
    s->noteStarted = 1;
    if (s->h->noteStart) {
        WERTFLook look;
        ResolveLook(s, &Now(s)->look, &look);
        s->h->noteStart(s->h->context, s->endnote, &look);
    }
}

/// Hands over the text kept so far. Control characters are left out and an unpaired surrogate
/// becomes U+FFFD, so the text always makes valid XML.
static void Flush(Scanner *s) {
    if (!s->count)
        return;
    size_t n = 0;
    for (size_t i = 0; i < s->count; i++) {
        uint16_t u = s->units[i];
        if (u < 0x20 || u == 0xFFFE || u == 0xFFFF)
            continue;
        if (u >= 0xD800 && u <= 0xDBFF) {
            if (i + 1 < s->count && s->units[i + 1] >= 0xDC00 && s->units[i + 1] <= 0xDFFF) {
                s->units[n++] = u;
                s->units[n++] = s->units[++i];
                continue;
            }
            u = 0xFFFD;
        } else if (u >= 0xDC00 && u <= 0xDFFF) {
            u = 0xFFFD;
        }
        s->units[n++] = u;
    }
    s->count = 0;
    if (n && s->h->text) {
        WERTFLook look;
        ResolveLook(s, &s->bufferLook, &look);
        s->h->text(s->h->context, s->units, n, &look);
    }
}

static void Append(Scanner *s, uint16_t unit) {
    State *now = Now(s);
    if (s->count && !SameLook(&s->bufferLook, &now->look))
        Flush(s);
    StartNote(s);
    if (s->count == s->capacity) {
        size_t capacity = s->capacity ? s->capacity * 2 : 256;
        uint16_t *units = realloc(s->units, capacity * sizeof *units);
        if (!units) {
            s->failed = 1;
            return;
        }
        s->units = units;
        s->capacity = capacity;
    }
    if (!s->count)
        s->bufferLook = now->look;
    s->units[s->count++] = unit;
    s->pending = 1;
}

static void Mark(Scanner *s, WERTFMark mark) {
    Flush(s);
    StartNote(s);
    if (s->h->mark) {
        WERTFLook look;
        ResolveLook(s, &Now(s)->look, &look);
        s->h->mark(s->h->context, mark, &look);
    }
    s->pending = 1;
}

static void Heading(Scanner *s, const Para *para, WERTFParagraph *out) {
    if (para->outline >= 0 && para->outline < 9) {
        out->heading = para->outline + 1;
        return;
    }
    for (int i = 0; i < s->styleCount; i++)
        if (s->styleNumber[i] == para->style) {
            out->heading = s->styleOutline[i];
            return;
        }
}

/// Ends the paragraph: as a cell when `cell`.
static void EndParagraph(Scanner *s, int cell) {
    Flush(s);
    StartNote(s);
    const Para *para = &Now(s)->para;
    WERTFParagraph out;
    memset(&out, 0, sizeof out);
    out.alignment = para->alignment;
    out.leftIndent = para->leftIndent;
    out.firstIndent = para->firstIndent;
    out.inTable = para->inTable != 0;
    out.pageBreakBefore = para->pageBreakBefore != 0;
    out.listText = s->listText != 0;
    Heading(s, para, &out);
    if (s->listText)
        Lost(s, WERTFLostListItem);
    if (cell && s->h->cell)
        s->h->cell(s->h->context, &out);
    else if (!cell && s->h->paragraph)
        s->h->paragraph(s->h->context, &out);
    s->pending = 0;
    s->listText = s->saidHidden = s->saidDeleted = s->saidRevised = s->saidCharacters = 0;
}

static void AddPictureByte(Scanner *s, uint8_t byte) {
    if (s->pictureLength == s->pictureCapacity) {
        size_t capacity = s->pictureCapacity ? s->pictureCapacity * 2 : 4096;
        uint8_t *bytes = realloc(s->picture, capacity);
        if (!bytes) {
            s->failed = 1;
            return;
        }
        s->picture = bytes;
        s->pictureCapacity = capacity;
    }
    s->picture[s->pictureLength++] = byte;
}

static void EndPicture(Scanner *s) {
    if (s->pictureFormat && s->pictureLength) {
        int width = s->goalWidth > 0 ? s->goalWidth : s->pixelWidth * 15;
        int height = s->goalHeight > 0 ? s->goalHeight : s->pixelHeight * 15;
        width = (int)((long long)width * s->scaleX / 100);
        height = (int)((long long)height * s->scaleY / 100);
        Flush(s);
        StartNote(s);
        if (s->h->picture)
            s->h->picture(s->h->context, (WERTFPictureFormat)s->pictureFormat, s->picture,
                          s->pictureLength, width > 0 ? width : 0, height > 0 ? height : 0);
        s->pending = 1;
    } else if (s->pictureOther || s->pictureLength) {
        Lost(s, WERTFLostPictureFormat);
    }
    s->pictureDepth = -1;
    s->pictureLength = 0;
}

static int StartsWithWord(const char *text, const char *word) {
    size_t n = strlen(word);
    for (size_t i = 0; i < n; i++)
        if (tolower((unsigned char)text[i]) != word[i])
            return 0;
    return text[n] == 0 || isspace((unsigned char)text[n]);
}

/// The address of a HYPERLINK field, or 0 when it is not a link to outside (\l jumps inside).
static size_t LinkAddress(const char *instruction, const char **address) {
    const char *p = instruction;
    while (isspace((unsigned char)*p))
        p++;
    if (!StartsWithWord(p, "hyperlink"))
        return 0;
    p += 9;
    for (;;) {
        while (isspace((unsigned char)*p))
            p++;
        if (!*p)
            return 0;
        if (*p == '\\') {
            if (p[1] == 'l')
                return 0;
            p += 2; // a switch such as \o, whose argument is skipped next
            while (isspace((unsigned char)*p))
                p++;
            if (*p == '"') {
                const char *end = strchr(p + 1, '"');
                p = end ? end + 1 : p + strlen(p);
            } else {
                while (*p && !isspace((unsigned char)*p))
                    p++;
            }
            continue;
        }
        const char *start = p, *end;
        if (*p == '"') {
            start = p + 1;
            end = strchr(start, '"');
            if (!end)
                end = start + strlen(start);
        } else {
            end = p;
            while (*end && !isspace((unsigned char)*end))
                end++;
        }
        *address = start;
        return (size_t)(end - start);
    }
}

static void StartResult(Scanner *s) {
    if (!s->fieldCount)
        return;
    Field *f = &s->fields[s->fieldCount - 1];
    f->instruction[f->instructionLength] = 0;
    f->resultDepth = s->depth;
    const char *address = NULL;
    size_t length = LinkAddress(f->instruction, &address);
    if (length) {
        Flush(s);
        StartNote(s);
        f->link = 1;
        if (s->h->linkStart)
            s->h->linkStart(s->h->context, address, length);
        return;
    }
    const char *p = f->instruction;
    while (isspace((unsigned char)*p))
        p++;
    if (*p && !StartsWithWord(p, "hyperlink"))
        Lost(s, WERTFLostField);
}

static void EndLink(Scanner *s, Field *f) {
    if (!f->link)
        return;
    Flush(s);
    f->link = 0;
    if (s->h->linkEnd)
        s->h->linkEnd(s->h->context);
}

static void EndFontEntry(Scanner *s) {
    s->fontAt = -1;
}

static void EndStyleEntry(Scanner *s) {
    if (s->styleAt < 0)
        return;
    int i = s->styleAt;
    s->styleAt = -1;
    if (s->styleOutline[i] > 0)
        return; // set by \outlinelevel
    const char *name = s->styleName[i];
    while (*name == ' ')
        name++;
    if (!strncasecmp(name, "heading ", 8)) {
        int level = atoi(name + 8);
        if (level >= 1 && level <= 9)
            s->styleOutline[i] = level;
    }
}

/// A character of text, wherever the current destination wants it.
static void Character(Scanner *s, uint16_t unit) {
    State *now = Now(s);
    switch (now->destination) {
    case DFontTable:
        if (unit == ';') {
            EndFontEntry(s);
        } else if (s->fontAt >= 0) {
            size_t n = strlen(s->fontName[s->fontAt]);
            if (unit >= 0x20 && unit < 0x7F) {
                if (n + 1 < kNameLength)
                    s->fontName[s->fontAt][n] = (char)unit;
            } else {
                s->fontAscii[s->fontAt] = 0;
            }
        }
        return;
    case DColorTable:
        if (unit == ';' && s->colorCount < kMaxColors) {
            s->colors[s->colorCount++] =
                s->colorGiven ? ((long)s->red << 16) | ((long)s->green << 8) | s->blue : -1;
            s->red = s->green = s->blue = s->colorGiven = 0;
        }
        return;
    case DStyleSheet:
        if (unit == ';') {
            EndStyleEntry(s);
        } else if (s->styleAt >= 0 && unit >= 0x20 && unit < 0x7F) {
            size_t n = strlen(s->styleName[s->styleAt]);
            if (n + 1 < kNameLength)
                s->styleName[s->styleAt][n] = (char)unit;
        }
        return;
    case DInstruction:
        if (s->fieldCount && unit < 0x80) {
            Field *f = &s->fields[s->fieldCount - 1];
            if (f->instructionLength + 1 < (int)sizeof f->instruction)
                f->instruction[f->instructionLength++] = (char)unit;
        }
        return;
    case DNormal:
    case DListText:
        if (now->hidden) {
            if (!s->saidHidden)
                Lost(s, WERTFLostHiddenText);
            s->saidHidden = 1;
            return;
        }
        if (now->deleted) {
            if (!s->saidDeleted)
                Lost(s, WERTFLostTrackedChange);
            s->saidDeleted = 1;
            return;
        }
        if (now->destination == DListText)
            s->listText = 1;
        Append(s, unit);
        return;
    default:
        return;
    }
}

static int HexValue(uint8_t c) {
    if (c >= '0' && c <= '9')
        return c - '0';
    if (c >= 'a' && c <= 'f')
        return c - 'a' + 10;
    if (c >= 'A' && c <= 'F')
        return c - 'A' + 10;
    return -1;
}

/// A byte of text, plain or written \'hh, in the current font's code page.
static void Byte(Scanner *s, uint8_t byte) {
    State *now = Now(s);
    if (now->destination == DSkip)
        return;
    if (now->destination == DPicture) {
        int v = HexValue(byte);
        if (v < 0)
            return;
        if (s->hexHigh < 0) {
            s->hexHigh = v;
        } else {
            AddPictureByte(s, (uint8_t)(s->hexHigh << 4 | v));
            s->hexHigh = -1;
        }
        return;
    }
    if (s->lead) {
        s->lead = 0;
        Character(s, 0xFFFD);
        return;
    }
    if (byte < 0x80) {
        Character(s, byte);
        return;
    }
    int codePage = CurrentCodePage(s);
    if (codePage == -2) {
        Character(s, SymbolCharacter(byte));
        return;
    }
    if (IsDoubleByte(codePage) && IsLeadByte(codePage, byte)) {
        s->lead = 1;
        if (!s->saidCharacters && (now->destination == DNormal || now->destination == DListText))
            Lost(s, WERTFLostCharacters);
        s->saidCharacters = 1;
        return;
    }
    uint16_t unit = WERTFCodePageCharacter(codePage, byte);
    if (!unit)
        unit = WERTFCodePageCharacter(1252, byte);
    Character(s, unit);
}

static void Unicode(Scanner *s, long value) {
    if (value < 0)
        value += 65536;
    uint16_t unit = (uint16_t)value;
    if (unit >= 0xF020 && unit <= 0xF0FF) // a symbol font's character, as Word writes it
        unit = SymbolCharacter((uint8_t)(unit - 0xF000));
    Character(s, unit);
}

static int CompareWord(const void *key, const void *entry) {
    return strcmp((const char *)key, *(const char *const *)entry);
}

static Word Lookup(const char *name) {
    const void *found = bsearch(name, kWords, sizeof kWords / sizeof kWords[0], sizeof kWords[0],
                                CompareWord);
    return found ? ((const WordEntry *)found)->word : W_unknown;
}

static void SetDestination(Scanner *s, Destination d) {
    Now(s)->destination = d;
}

static int InBody(Scanner *s) {
    return s->noteDepth < 0 && s->partDepth < 0;
}

static void StartPart(Scanner *s, WERTFPart part) {
    if (s->partDepth >= 0 || s->noteDepth >= 0) {
        SetDestination(s, DSkip);
        return;
    }
    Flush(s);
    s->partDepth = s->depth;
    s->partPending = s->pending;
    s->pending = 0;
    if (s->h->partStart)
        s->h->partStart(s->h->context, part);
}

/// A control word in the body, a note, a header or a list label.
static void TextWord(Scanner *s, Word word, int has, long n) {
    State *now = Now(s);
    Look *look = &now->look;
    Para *para = &now->para;
    int on = !has || n != 0;
    switch (word) {
    // the document
    case W_ansi: s->codePage = 1252; break;
    case W_mac: case W_pc: case W_pca: s->codePage = 1252; break;
    case W_ansicpg: if (has) s->codePage = (int)n; break;
    case W_deff: if (has) s->defaultFont = (int)n; break;
    case W_uc: if (has && n >= 0 && n < 10) now->uc = (int)n; break;
    case W_u: if (has) { Unicode(s, n); s->skip = now->uc; } break;
    // destinations
    case W_fonttbl: SetDestination(s, DFontTable); s->fontAt = -1; break;
    case W_colortbl: SetDestination(s, DColorTable); s->colorCount = 0; break;
    case W_stylesheet: SetDestination(s, DStyleSheet); s->styleAt = -1; break;
    case W_pict:
        if (s->pictureDepth >= 0) { SetDestination(s, DSkip); break; }
        SetDestination(s, DPicture);
        s->pictureDepth = s->depth;
        s->pictureFormat = s->pictureOther = s->goalWidth = s->goalHeight = 0;
        s->pixelWidth = s->pixelHeight = 0;
        s->scaleX = s->scaleY = 100;
        s->hexHigh = -1;
        s->pictureLength = 0;
        break;
    case W_listtext: case W_pntext: SetDestination(s, DListText); break;
    case W_field:
        if (s->fieldCount < kMaxFields) {
            Field *f = &s->fields[s->fieldCount++];
            memset(f, 0, sizeof *f);
            f->depth = s->depth;
            f->resultDepth = -1;
        }
        break;
    case W_fldinst: SetDestination(s, DInstruction); break;
    case W_fldrslt: StartResult(s); break;
    case W_footnote:
        if (!InBody(s)) { SetDestination(s, DSkip); break; }
        Flush(s);
        s->noteDepth = s->depth;
        s->noteStarted = s->endnote = 0;
        s->notePending = s->pending;
        s->pending = 0;
        break;
    case W_ftnalt: if (s->noteDepth >= 0 && !s->noteStarted) s->endnote = 1; break;
    case W_header: case W_headerr: StartPart(s, WERTFHeader); break;
    case W_footer: case W_footerr: StartPart(s, WERTFFooter); break;
    case W_headerf: case W_headerl: case W_footerf: case W_footerl:
        Lost(s, WERTFLostHeaderVariant);
        SetDestination(s, DSkip);
        break;
    case W_shp: case W_do: Lost(s, WERTFLostShape); SetDestination(s, DSkip); break;
    case W_object: Lost(s, WERTFLostObject); SetDestination(s, DSkip); break;
    case W_annotation: Lost(s, WERTFLostComment); SetDestination(s, DSkip); break;
    case W_shppict: break;
    case W_aftncn: case W_aftnsep: case W_aftnsepc: case W_atnauthor: case W_atndate:
    case W_atnicn: case W_atnid: case W_atnparent: case W_atnref: case W_atrfend:
    case W_atrfstart: case W_author: case W_background: case W_bkmkend: case W_bkmkstart:
    case W_colorschememapping: case W_datastore: case W_docvar: case W_falt: case W_filetbl:
    case W_fname: case W_ftncn: case W_ftnsep: case W_ftnsepc: case W_generator: case W_info:
    case W_latentstyles: case W_listoverridetable: case W_listtable: case W_mmathPr:
    case W_nonesttables: case W_nonshppict: case W_objdata: case W_panose: case W_pgdsctbl:
    case W_pn: case W_private: case W_result: case W_revtbl: case W_rsidtbl: case W_shprslt:
    case W_tc: case W_template: case W_themedata: case W_txe: case W_userprops:
    case W_wgrffmtfilter: case W_xe: case W_xmlnstbl:
        SetDestination(s, DSkip);
        break;
    // characters
    case W_par: EndParagraph(s, 0); break;
    case W_sect: if (s->pending) EndParagraph(s, 0); break;
    case W_line: Mark(s, WERTFLineBreak); break;
    case W_tab: Mark(s, WERTFTab); break;
    case W_page: Mark(s, WERTFPageBreak); break;
    case W_emdash: Character(s, 0x2014); break;
    case W_endash: Character(s, 0x2013); break;
    case W_bullet: Character(s, 0x2022); break;
    case W_lquote: Character(s, 0x2018); break;
    case W_rquote: Character(s, 0x2019); break;
    case W_ldblquote: Character(s, 0x201C); break;
    case W_rdblquote: Character(s, 0x201D); break;
    case W_emspace: Character(s, 0x2003); break;
    case W_enspace: Character(s, 0x2002); break;
    case W_qmspace: Character(s, 0x2005); break;
    case W_zwj: Character(s, 0x200D); break;
    case W_zwnj: Character(s, 0x200C); break;
    case W_zwbo: Character(s, 0x200B); break;
    // the look of text
    case W_plain: DefaultLook(look); now->hidden = now->deleted = 0; break;
    case W_b: look->bold = on; break;
    case W_i: look->italic = on; break;
    case W_strike: case W_striked: look->strike = on; break;
    case W_ul: case W_uld: case W_uldash: case W_uldashd: case W_uldashdd: case W_uldb:
    case W_ulhwave: case W_ulldash: case W_ulth: case W_ulthd: case W_ulthdash:
    case W_ulthdashd: case W_ulthdashdd: case W_ulthldash: case W_ululdbwave: case W_ulw:
    case W_ulwave:
        look->underline = on;
        break;
    case W_ulnone: look->underline = 0; break;
    case W_super: look->vertAlign = 1; break;
    case W_sub: look->vertAlign = 2; break;
    case W_nosupersub: look->vertAlign = 0; break;
    case W_fs: if (has && n > 0 && n < 3200) look->halfPoints = (int)n; break;
    case W_cf: if (has) look->color = (int)n; break;
    case W_highlight: case W_cb: case W_chcbpat: if (has) look->highlight = (int)n; break;
    case W_f: if (has) look->font = (int)n; break;
    case W_v: now->hidden = on; break;
    case W_deleted: now->deleted = on; break;
    case W_revised:
        if (on && !s->saidRevised)
            Lost(s, WERTFLostTrackedChange);
        s->saidRevised = 1;
        break;
    // paragraphs
    case W_pard: DefaultPara(para); break;
    case W_ql: para->alignment = 0; break;
    case W_qc: para->alignment = 1; break;
    case W_qr: para->alignment = 2; break;
    case W_qj: case W_qd: para->alignment = 3; break;
    case W_s: if (has) para->style = (int)n; break;
    case W_outlinelevel: if (has) para->outline = (int)n; break;
    case W_li: case W_lin: if (has) para->leftIndent = (int)n; break;
    case W_fi: if (has) para->firstIndent = (int)n; break;
    case W_intbl: para->inTable = 1; break;
    case W_pagebb: para->pageBreakBefore = on; break;
    case W_cols: if (has && n > 1 && !s->saidColumns) { Lost(s, WERTFLostColumns); s->saidColumns = 1; } break;
    // tables
    case W_trowd: s->edgeCount = 0; s->merged = 0; break;
    case W_cellx: if (has && s->edgeCount < kMaxEdges) s->edges[s->edgeCount++] = (int)n; break;
    case W_clmgf: case W_clmrg: case W_clvmgf: case W_clvmrg: s->merged = 1; break;
    case W_cell:
        EndParagraph(s, InBody(s));
        break;
    case W_row:
        if (InBody(s)) {
            Flush(s);
            if (s->h->row)
                s->h->row(s->h->context, s->edges, s->edgeCount, s->merged);
            s->pending = 0;
            s->saidNested = 0;
        }
        break;
    case W_nestcell:
        if (!s->saidNested)
            Lost(s, WERTFLostNestedTable);
        s->saidNested = 1;
        Mark(s, WERTFTab);
        break;
    case W_nestrow: Mark(s, WERTFLineBreak); break;
    default: break;
    }
}

static void HandleWord(Scanner *s, const char *name, int has, long n) {
    int starred = s->star;
    s->star = 0;
    State *now = Now(s);
    Word word = Lookup(name);
    if (starred && now->destination != DSkip) {
        if (word == W_fldinst || word == W_shppict) {
            // known, read as usual below
        } else if (word == W_annotation) {
            Lost(s, WERTFLostComment);
            SetDestination(s, DSkip);
            return;
        } else {
            SetDestination(s, DSkip);
            return;
        }
    }
    switch (now->destination) {
    case DSkip:
        return;
    case DFontTable:
        if (word == W_f && has) {
            if (s->fontCount < kMaxFonts) {
                int i = s->fontCount++;
                s->fontNumber[i] = (int)n;
                s->fontCodePage[i] = 0;
                s->fontAscii[i] = 1;
                s->fontName[i][0] = 0;
                s->fontAt = i;
            } else {
                s->fontAt = -1;
            }
        } else if (word == W_fcharset && has && s->fontAt >= 0) {
            s->fontCodePage[s->fontAt] = CharsetCodePage(s, (int)n);
        } else if (word == W_u && has) {
            Unicode(s, n);
            s->skip = now->uc;
        }
        return;
    case DColorTable:
        if (word == W_red && has) { s->red = (int)(n & 255); s->colorGiven = 1; }
        if (word == W_green && has) { s->green = (int)(n & 255); s->colorGiven = 1; }
        if (word == W_blue && has) { s->blue = (int)(n & 255); s->colorGiven = 1; }
        return;
    case DStyleSheet:
        if (word == W_s && has && s->styleCount < kMaxStyles) {
            int i = s->styleCount++;
            s->styleNumber[i] = (int)n;
            s->styleOutline[i] = 0;
            s->styleName[i][0] = 0;
            s->styleAt = i;
        } else if (word == W_outlinelevel && has && s->styleAt >= 0 && n >= 0 && n < 9) {
            s->styleOutline[s->styleAt] = (int)n + 1;
        }
        return;
    case DPicture:
        switch (word) {
        case W_pngblip: s->pictureFormat = WERTFPicturePNG; break;
        case W_jpegblip: s->pictureFormat = WERTFPictureJPEG; break;
        case W_emfblip: case W_wmetafile: case W_dibitmap: case W_wbitmap: case W_macpict:
        case W_pmmetafile:
            s->pictureOther = 1;
            break;
        case W_picwgoal: if (has) s->goalWidth = (int)n; break;
        case W_pichgoal: if (has) s->goalHeight = (int)n; break;
        case W_picw: if (has) s->pixelWidth = (int)n; break;
        case W_pich: if (has) s->pixelHeight = (int)n; break;
        case W_picscalex: if (has && n > 0) s->scaleX = (int)n; break;
        case W_picscaley: if (has && n > 0) s->scaleY = (int)n; break;
        default: break;
        }
        return;
    case DInstruction:
        if (word == W_u && has) {
            Unicode(s, n);
            s->skip = now->uc;
        }
        return;
    default:
        TextWord(s, word, has, n);
    }
}

static void HandleSymbol(Scanner *s, uint8_t c) {
    if (c == '*') {
        s->star = 1;
        return;
    }
    s->star = 0;
    Destination d = Now(s)->destination;
    if (d == DSkip || d == DPicture)
        return;
    switch (c) {
    case '\\': case '{': case '}': Character(s, c); break;
    case '~': Character(s, 0x00A0); break;
    case '_': Character(s, 0x2011); break;
    case '\n': case '\r':
        if (d == DNormal || d == DListText)
            EndParagraph(s, 0);
        break;
    default: break; // \- optional hyphen, \: and \| index marks
    }
}

static void Open(Scanner *s) {
    if (s->depth + 1 >= kMaxDepth) {
        s->excess++;
        return;
    }
    s->stack[s->depth + 1] = s->stack[s->depth];
    s->depth++;
    s->star = 0;
    s->skip = 0;
}

static void Close(Scanner *s) {
    s->star = 0;
    s->skip = 0;
    if (s->excess) {
        s->excess--;
        return;
    }
    if (s->depth == 0)
        return;
    int d = s->depth;
    if (s->pictureDepth == d)
        EndPicture(s);
    if (Now(s)->destination == DFontTable)
        EndFontEntry(s);
    if (Now(s)->destination == DStyleSheet)
        EndStyleEntry(s);
    while (s->fieldCount) {
        Field *f = &s->fields[s->fieldCount - 1];
        if (f->resultDepth == d) {
            EndLink(s, f);
            f->resultDepth = -1;
        }
        if (f->depth != d)
            break;
        EndLink(s, f);
        s->fieldCount--;
    }
    if (s->noteDepth == d) {
        Flush(s);
        StartNote(s);
        if (s->pending)
            EndParagraph(s, 0);
        s->noteDepth = -1;
        if (s->h->noteEnd)
            s->h->noteEnd(s->h->context);
        s->pending = 1; // the note's mark is in the paragraph
    }
    if (s->partDepth == d) {
        Flush(s);
        if (s->pending)
            EndParagraph(s, 0);
        s->partDepth = -1;
        if (s->h->partEnd)
            s->h->partEnd(s->h->context);
        s->pending = s->partPending;
    }
    s->depth--;
}

static int IsLetter(uint8_t c) {
    return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
}

WERTFStatus WERTFScan(const uint8_t *bytes, size_t length, const WERTFHandler *handler) {
    size_t i = 0;
    while (i < length && (bytes[i] == ' ' || bytes[i] == '\r' || bytes[i] == '\n' || bytes[i] == '\t'))
        i++;
    if (length - i < 5 || memcmp(bytes + i, "{\\rtf", 5) != 0)
        return WERTFNotRTF;
    Scanner *s = calloc(1, sizeof *s);
    if (!s)
        return WERTFOutOfMemory;
    s->h = handler;
    s->codePage = 1252;
    s->defaultFont = -1;
    s->fontAt = s->styleAt = -1;
    s->pictureDepth = s->noteDepth = s->partDepth = -1;
    s->hexHigh = -1;
    DefaultLook(&s->stack[0].look);
    DefaultPara(&s->stack[0].para);
    s->stack[0].uc = 1;
    while (i < length && !s->failed) {
        uint8_t c = bytes[i];
        if (c == '{') {
            i++;
            Open(s);
            continue;
        }
        if (c == '}') {
            i++;
            Close(s);
            continue;
        }
        if (c == '\\' && i + 1 < length) {
            i++;
            if (IsLetter(bytes[i])) {
                char name[33];
                int n = 0;
                while (i < length && IsLetter(bytes[i])) {
                    if (n < 32)
                        name[n++] = (char)bytes[i];
                    i++;
                }
                name[n] = 0;
                int has = 0, negative = 0;
                long value = 0;
                if (i < length && bytes[i] == '-' && i + 1 < length && isdigit(bytes[i + 1])) {
                    negative = 1;
                    i++;
                }
                int digits = 0;
                while (i < length && isdigit(bytes[i])) {
                    if (digits < 10)
                        value = value * 10 + (bytes[i] - '0');
                    digits++;
                    i++;
                    has = 1;
                }
                if (negative)
                    value = -value;
                if (i < length && bytes[i] == ' ')
                    i++;
                if (!strcmp(name, "bin")) {
                    size_t count = has && value > 0 ? (size_t)value : 0;
                    if (count > length - i)
                        count = length - i;
                    if (s->skip > 0) {
                        s->skip--;
                    } else if (Now(s)->destination == DPicture) {
                        for (size_t k = 0; k < count && !s->failed; k++)
                            AddPictureByte(s, bytes[i + k]);
                    }
                    i += count;
                    continue;
                }
                if (s->skip > 0) {
                    s->skip--;
                    continue;
                }
                HandleWord(s, name, has, value);
                continue;
            }
            uint8_t symbol = bytes[i++];
            if (symbol == '\'') {
                int high = i < length ? HexValue(bytes[i]) : -1;
                int low = i + 1 < length ? HexValue(bytes[i + 1]) : -1;
                if (high >= 0 && low >= 0)
                    i += 2;
                if (s->skip > 0) {
                    s->skip--;
                    continue;
                }
                if (high >= 0 && low >= 0)
                    Byte(s, (uint8_t)(high << 4 | low));
                continue;
            }
            if (s->skip > 0 && symbol != '*') {
                s->skip--;
                continue;
            }
            HandleSymbol(s, symbol);
            continue;
        }
        i++;
        if (c == '\r' || c == '\n')
            continue;
        if (s->skip > 0) {
            s->skip--;
            continue;
        }
        s->star = 0;
        if (c == '\t' && (Now(s)->destination == DNormal || Now(s)->destination == DListText)) {
            Mark(s, WERTFTab);
            continue;
        }
        Byte(s, c);
    }
    while (s->depth > 0 && !s->failed)
        Close(s);
    if (!s->failed) {
        Flush(s);
        if (s->pending)
            EndParagraph(s, 0);
    }
    WERTFStatus status = s->failed ? WERTFOutOfMemory : WERTFOK;
    free(s->units);
    free(s->picture);
    free(s);
    return status;
}
