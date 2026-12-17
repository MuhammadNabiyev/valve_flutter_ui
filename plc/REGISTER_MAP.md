# Registr xəritəsi (versiya 1)

Modbus TCP, port 502, unit 1, yalnız **holding registerlər** (FC03 oxuma, FC16 yazma). Nömrələr sıfırdan başlayır və
`DB_Modbus.HR[...]` indeksi ilə eynidir. `i` yuvanın nömrəsidir, sıfırdan başlayır.

## Sistem

| HR | Kim yazır | Məna |
|---|---|---|
| 0 | PLC | `0x5643`: bu PLC-də ValveControl proqramı var |
| 1 | PLC | xəritənin versiyası |
| 2 | PLC | ürək döyüntüsü, saniyədə bir artır |
| 3 | PLC | bit0 RUN, bit1 qəza stopu basılıb, bit2 serverlə əlaqə var, bit3 nasazlıq var, bit4 konfiqurasiya var |
| 4, 5, 6 | PLC | maksimum say: 64 klapan, 32 nasos, 64 ötürücü |
| 8 | PLC | cavab verilmiş konfiqurasiya nömrəsi |
| 9 | PLC | nəticə: 1 qəbul, 2 nəsə hərəkət edir, 3 say səhvdir, 4 yoxlama cəmi səhvdir |
| 10 | PLC | işləyən konfiqurasiyanın reviziyası (0 = boşdur) |
| 11, 12, 13 | PLC | işləyən klapan, nasos, ötürücü sayı |
| 14 | PLC | cavab verilmiş ümumi əmrin nömrəsi |
| 20 | Server | ürək döyüntüsü. 5 s dəyişməsə, PLC əlaqəni itmiş sayır |
| 21 | Server | ümumi əmr: 1 nasazlıqları sıfırla, 2 hamısını dayandır, 3 bütün klapanları bağla |
| 22 | Server | ümumi əmrin nömrəsi, dəyişəndə əmr icra olunur |
| 24 | Server | konfiqurasiyanın nömrəsi, dəyişəndə siyahı qəbul edilir |
| 25 | Server | reviziya |
| 26, 27, 28 | Server | klapan, nasos, ötürücü sayı |
| 29 | Server | HR[3000..4455] cəmi, mod 65536 |
| 30 | Server | qəza stopunun giriş ünvanı |

## Vəziyyət (PLC yazır)

**Klapan**: `100 + 8*i`, i = 0..63

| + | Məna |
|---|---|
| 0 | bit0 tam açıq, bit1 tam bağlı, bit2 açılır, bit3 bağlanır, bit4 nasazlıq, bit5 yerli rejim, bit6 qəza stopu, bit7 hazırdır, bit8 mövqe ölçülür, bit9 yuva istifadə olunur |
| 1 | mövqe 0..1000 (0.1 %) |
| 2 | nasazlıq: 1 gediş vaxtı bitdi, 2 hər iki son açar, 3 mühərrik mühafizəsi, 4 mövqe siqnalı yoxdur |
| 3 | cavab verilmiş əmrin nömrəsi |
| 4 | nəticə: 1 qəbul, 2 yerli rejim, 3 qəza stopu, 4 nasazlıq, 5 dəstəklənmir |
| 5 | cari hədəf 0..1000 |
| 6 | son hərəkətin müddəti, 0.1 s |
| 7 | tam açılma sayı |

**Nasos**: `700 + 8*i`, i = 0..31. `+0` bit0 işləyir, bit1 işə düşür, bit2 dayanır, bit4 nasazlıq, bit5 yerli,
bit6 bloklanıb, bit7 hazırdır, bit9 yuva istifadə olunur · `+1` sürət 0..1000 · `+2` nasazlıq (3 mühərrik, 5 əks əlaqə
gəlmədi, 6 əks əlaqə itdi) · `+3` cavab nömrəsi · `+4` nəticə (6 = şərt klapanı bağlıdır) · `+5` sürət tapşırığı ·
`+6` iş saatı · `+7` işə salınma sayı

**Ötürücü**: `1000 + 2*i`, i = 0..63. `+0` xam dəyər, Siemens 4-20 mA: 0..27648 · `+1` bit0 siqnal etibarlıdır, bit1
yuva istifadə olunur

## Əmrlər (server yazır, üç registr bir FC16 paketində)

**Klapan**: `2000 + 4*i`. `+0` hədəf 0..1000 · `+1` əmr: 1 aç, 2 bağla, 3 mövqeyə get, 4 dayan, 5 sıfırla · `+2` nömrə

**Nasos**: `2300 + 4*i`. `+0` sürət 0..1000 · `+1` əmr: 1 işə sal, 2 dayandır, 3 sürəti dəyiş, 5 sıfırla · `+2` nömrə

PLC əmri yalnız **nömrə dəyişəndə** icra edir. Ona görə əlaqə qırılıb bərpa olunanda köhnə əmr təkrarlanmır.

## Konfiqurasiya (server yazır)

Giriş/çıxış ünvanı: diskret `bayt*8 + bit`, analoq baytın nömrəsi, `65535` = qoşulmayıb.

- **Klapan** `3000 + 12*i`: növ (1 aç/bağla, 2 mövqeli), DI açıq, DI bağlı, DI saz, DI uzaqdan, DO aç, DO bağla, AI
  mövqe, gediş müddəti (0.1 s), server itəndə (0 qal, 1 bağla, 2 aç), dəqiqlik (0.1 %)
- **Nasos** `3800 + 12*i`: növ (1 birbaşa, 2 çeviricili), DI işləyir, DI saz, DI uzaqdan, DO işə sal, AQ sürət, AI
  sürət, əks əlaqə müddəti (0.1 s), server itəndə (0 davam, 1 dayan), şərt klapanı (1..64, 0 = yoxdur)
- **Ötürücü** `4200 + 4*i`: növ (1 = 4-20 mA), AI ünvanı

## Adlar (server yazır, PLC məntiqi istifadə etmir)

Yerli HMI paneli və simulyator avadanlığı adı ilə göstərə bilsin deyə. Hər ad 12 bayt UTF-8, hər registrdə iki bayt:
klapan `5000 + 6*i`, nasos `5400 + 6*i`, ötürücü `5600 + 6*i`.
