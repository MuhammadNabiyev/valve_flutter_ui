# ValveControl

Zavodda klapan və nasosları uzaqdan görmək və idarə etmək üçün sistem. Zavodun planı çəkilir, hər avadanlığın real
vəziyyəti canlı görünür, əmr PLC-yə gedir və nəticəsi izlənir. İnternet lazım deyil: hər şey zavodun öz şəbəkəsindədir.

```
Operatorun kompüteri          Zavodun serveri            PLC                    Sahə
ValveControl.exe   ──HTTP──►  backend/ (Node)  ──Modbus TCP──►  plc/ (SCL)  ──►  klapanlar, nasoslar
                   ◄─canlı──                   ◄───────────────             ◄──  son açarlar, 4–20 mA
```

| Qovluq | Nədir |
|---|---|
| [lib/](lib) | Operator proqramı (Flutter, Windows) |
| [backend/](backend) | Server: istifadəçilər, planlar, həyəcanlar, tarixçə, PLC ilə mübadilə |
| [plc/](plc/README.md) | PLC proqramı (Siemens SCL) və TIA Portal təlimatı |
| [simulator/](simulator) | PLC simulyatoru: eyni SCL kodunu işlədir, kanalları və klapanları göstərir |
| [packages/plant3d](packages/plant3d) | Zavodun 3D görünüşü |
| [packages/axin](packages/axin) | Sxem və redaktor kitabxanası |
| [packages/vc_ui](packages/vc_ui) | Düymələr, cədvəllər, rənglər: [DESIGN.md](DESIGN.md) |
| [packages/plc_core](packages/plc_core) | SCL kodunu icra edən mühərrik, sahə modeli, Modbus server |

## İşə salmaq

Hazır paket (heç nə quraşdırmaq lazım deyil):

```
node tools/release.mjs          →  dist/ValveControl
```

İşləyərkən:

```
cd backend && npm install && npm start      server, port 4000. İlk giriş: admin / admin
cd simulator && flutter run -d windows      PLC simulyatoru, Modbus TCP 502
flutter run -d windows                      operator proqramı
```

Plan üç görünüşdə açılır: **3D**, **Sxem**, **Xəritə**. 3D səhnə sxemdən özü qurulur, ayrıca modelləşdirmək lazım deyil.
Ona Microsoft Edge WebView2 lazımdır (Windows 11-də var). Yoxdursa, sxem və xəritə əvvəlki kimi işləyir.

Sonra proqramda: **Nümunə zavodu aç → PLC → ünvan 127.0.0.1 → Yoxla → Siyahını PLC-yə göndər**.

## Rollar

| | İzləyici `user` | Operator `superuser` | Admin `admin` |
|---|---|---|---|
| Baxmaq, tarixçə | ✓ | ✓ | ✓ |
| Əmr vermək, planı redaktə etmək | | ✓ | ✓ |
| İstifadəçi yaratmaq, PLC ayarı, zavodu silmək | | | ✓ |

Yeni istifadəçini admin yaradır və birdəfəlik şifrə verir. 3 səhv cəhd girişi 1 saat bağlayır.

## Sınaq mühiti

Real bazaya və real PLC-yə toxunmur.

```
node tools/test_env.mjs               proqramı başdan-ayağa özü sürür, şəkillər test_output/app qovluğunda
node tools/test_env.mjs --simulator   simulyatorun pəncərəsini sınayır
node tools/test_env.mjs --3d          3D görünüşü real pəncərədə sınayır (pəncərənin üstünü örtməyin)
node tools/test_env.mjs --serve       server və PLC-ni qaldırır, proqramı əl ilə açmaq üçün
node tools/test_env.mjs --text 100    Windows-da mətn ölçüsü başqa olan kompüter kimi

cd backend && npm test                server, real PLC proqramına qarşı
cd packages/plc_core && dart test     PLC məntiqi və SCL mühərriki
cd packages/axin && flutter test      sxem kitabxanası
```

## Server ayarları

`backend/.env` faylında, hamısı istəyə bağlıdır: `PORT` (4000), `DATA_DIR`, `MAP_FILE`, `HISTORY_DAYS` (90),
`POLL_MS` (200), `LOGIN_ATTEMPTS` (3), `LOGIN_LOCK_MINUTES` (60). Baza və açarlar `backend/data` qovluğundadır, ehtiyat
nüsxə üçün onu köçürmək kifayətdir. Xəritə `backend/data/map.mbtiles` faylındandır (OpenStreetMap, oflayn).
