# PLC proqramı

Dil: **SCL** (Siemens). CPU: **S7-1500** (məsələn CPU 1511-1 PN) və ya **S7-1200** (məsələn CPU 1215C).
Proqram hər zavodda eynidir: klapanların sayı, ünvanları və gediş vaxtı kodda yox, serverin göndərdiyi siyahıdadır.
Yeni klapan əlavə edəndə PLC proqramını dəyişmək lazım deyil.

Həddlər: 64 klapan, 32 nasos, 64 ötürücü.

## Kodu hansı ardıcıllıqla oxumaq

| Fayl | Nə edir |
|---|---|
| [90_Main.scl](src/90_Main.scl) | OB1. Bütün dövr dörd sətirdə: mübadilə, siyahı, nəzarət, avadanlıq |
| [40_FB_Valve.scl](src/40_FB_Valve.scl) | Bir klapan. Ən vacib blok: açma, bağlama, faizə gətirmə, nasazlıqlar |
| [41_FB_Pump.scl](src/41_FB_Pump.scl) | Bir nasos: işə salma, sürət, icazə klapanı |
| [50_FB_System.scl](src/50_FB_System.scl) | Qəza stopu, serverlə əlaqəyə nəzarət, ümumi əmrlər |
| [52_FB_Plant.scl](src/52_FB_Plant.scl) | Bütün yuvaları dövrə vurur, registrləri oxuyub yazır |
| [51_FB_Config.scl](src/51_FB_Config.scl) | Yeni siyahını yoxlayır və qəbul edir |
| [30_IoAccess.scl](src/30_IoAccess.scl) | Giriş və çıxışlara ünvanla müraciət |
| [10_Types.scl](src/10_Types.scl), [20_Data.scl](src/20_Data.scl) | Məlumat tipləri və blokları |
| [60_FB_Comm.scl](src/60_FB_Comm.scl) | Modbus TCP server |

Serverlə PLC arasındakı bütün registrlər: [REGISTER_MAP.md](REGISTER_MAP.md).

Kodu canlı görmək üçün PLC simulyatorunu açın, klapan seçin, "Proqram" bölməsinə keçin: icra olunan sətirlər və
dəyişənlərin dəyərləri görünür.

## TIA Portal-a yükləmə

TIA Portal V17 və ya yenisi.

1. Yeni layihə açın, CPU-nu və real modulları əlavə edin. Modulların ünvanlarını yazın: onlar ValveControl-da
   klapanın "PLC ünvanları" bölməsi ilə eyni olmalıdır (məsələn `I0.1`, `Q0.2`, `IW256`).
2. CPU-ya IP ünvan verin (zavodun şəbəkəsindən).
3. **External source files → Add new external file** ilə `src` qovluğundakı bütün `.scl` fayllarını əlavə edin.
4. Faylları **adındakı nömrə sırası ilə** (10, 20, 30 … 90) bir-bir seçib **Generate blocks from source** edin.
5. Layihədəki boş `Main [OB1]` əvəz olunacaq: razılaşın.
6. `FB_Comm` blokunda `MB_SERVER` qırmızı görünərsə: bloku açıb `Server` dəyişəninin versiyasını CPU-nun təklif etdiyi
   versiyaya dəyişin. `InterfaceId` (kodda 64) CPU-nun PROFINET interfeysinin aparat nömrəsi ilə eyni olmalıdır:
   **Device configuration → PROFINET interface → System constants**.
7. **Compile → Hardware and software (rebuild all)**, sonra **Download to device**.
8. ValveControl-da zavodu açın, **PLC** səhifəsində ünvanı yazıb **Yoxla**, sonra **Siyahını PLC-yə göndər** basın.

> Bu kod simulyatorda sətir-sətir icra olunaraq sınaqdan keçirilib, amma **TIA Portal-da hələ kompilyasiya olunmayıb**.
> İlk real PLC-dən əvvəl 3–7-ci addımları edib səhv çıxmadığına baxmaq mütləqdir.

## Naqillər

Bir klapan:

| Siqnal | Tip | Qeyd |
|---|---|---|
| Tam açıq | DI | son açar, 1 = klapan tam açıqdır |
| Tam bağlı | DI | son açar, 1 = klapan tam bağlıdır |
| Mühərrik sazdır | DI | istilik relesi, **1 = sazdır** (naqil qırılanda nasazlıq kimi görünür) |
| Uzaqdan rejim | DI | sahədəki seçici açar, 1 = uzaqdan |
| Aç, Bağla | DQ | aralıq rele və kontaktor. Kontaktorlar **bir-birini elektriklə də bloklamalıdır** |
| Mövqe | AI 4–20 mA | istəyə bağlı, yalnız faizə gedən klapanlarda |

Nasos: İşləyir (DI, kontaktorun köməkçi kontaktı), Mühərrik sazdır (DI), Uzaqdan rejim (DI), İşə sal (DQ), tezlik
çeviricisi varsa Sürət (AQ 4–20 mA) və Sürətin geri siqnalı (AI).

Siqnalı olmayan sahəni ValveControl-da boş saxlayın: PLC onu tələb etmir.

## Təhlükəsizlik

- **Qəza stopu naqillə işləməlidir.** Düymə kontaktorların qidalanmasını birbaşa kəsməlidir. PLC-yə gedən kontakt
  (normal bağlı, `1` = basılmayıb) yalnız proqramın vəziyyəti bilməsi üçündür. Bu proqram təhlükəsizlik (Safety/SIL)
  funksiyası deyil.
- "Aç" və "Bağla" çıxışları heç vaxt birlikdə verilmir, istiqamət dəyişəndə mühərrik əvvəlcə dayanır.
- Serverlə əlaqə 5 saniyədən çox kəsilərsə, hər klapan özünə yazılmış vəziyyətə keçir: olduğu yerdə qalır, bağlanır və
  ya açılır.
- Nasazlıq yadda qalır və yalnız operatorun "Sıfırla" əmri ilə silinir. Qəza stopundan sonra heç nə özbaşına işə düşmür.
