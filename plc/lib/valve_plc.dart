/// SCL fayllarının siyahısı: `plc/src`.
library;

const sclFiles = [
  '10_Types.scl',
  '20_Data.scl',
  '30_IoAccess.scl',
  '40_FB_Valve.scl',
  '41_FB_Pump.scl',
  '50_FB_System.scl',
  '51_FB_Config.scl',
  '52_FB_Plant.scl',
  '60_FB_Comm.scl',
  '90_Main.scl',
];
String sclAsset(String file) => 'packages/valve_plc/src/$file';
