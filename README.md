# NovaStoreDB---E-Ticaret-Veritaban-Projesi

## 📊 Veritabanı Şeması
![NovaStoreDB Şeması](https://github.com/kadirppkr53/NovaStoreDB---E-Ticaret-Veritaban-Projesi/blob/main/Ads%C4%B1z.png?raw=true)

# 🛒 NovaStoreDB - SQL Server E-Ticaret Database Project

Bu proje, bir e-ticaret platformunun uçtan uca veritabanı mimarisini, otomasyon süreçlerini, güvenlik denetimlerini (logging) ve raporlama altyapısını içermektedir. Proje, sadece veri saklama değil, veritabanı seviyesinde **Business Logic (İş Mantığı)** yönetimini simüle eder.



## 🛠️ Teknik Özellikler ve Mimari

Proje kapsamında uygulanan ileri seviye SQL pratikleri:

- **Gelişmiş Otomasyon (Triggers):** - `trg_SiparisDetayHareketleri`: Sipariş anında otomatik stok düşer, iptal durumunda stoğu iade eder ve yetersiz stokta işlemi engeller.
    - `trg_UrunHareketleri`: Fiyat değişimlerini eski/yeni farkıyla loglar.
    - `trg_MusteriHareketleri` & `trg_KategoriHareketleri`: Tüm CRUD operasyonlarını takip eder.
- **Audit Logging (Denetim Kayıtları):** Sistemdeki her kritik hareket; `SilinmeLoglari`, `UrunLoglari`, `KategoriLoglari` ve `SiparisLoglari` tablolarında işlem yapan kullanıcı ve bilgisayar adı bilgisiyle saklanır.
- **Performans Optimizasyonu:** Sık sorgulanan kolonlar (`FullName`, `OrderDate`, `CategoryID`) üzerinde **Non-Clustered Index** yapıları kullanılarak sorgu hızı artırılmıştır.
- **Veri Güvenliği:** Veritabanı tutarlılığını ölçmek için otomatik **Full Sistem Stres Testi** blokları eklenmiştir.

## 📂 Tablo Yapısı

- **Categories & Products:** Dinamik fiyat ve stok yönetimli ürün kataloğu.
- **Customers:** `Unique Email` kısıtlamalı müşteri veri tabanı.
- **Orders & OrderDetails:** Üst seviye sipariş bilgileri ve sepet bazlı alt detaylar.
- **Log Tabloları:** Geçmişe dönük sistem analizleri için audit trail yapısı.

## 🚀 Nasıl Çalıştırılır?

1. SQL Server Management Studio (SSMS) uygulamasını açın.
2. `NovaStoreDB_Full_Script.sql` dosyasındaki kodları kopyalayıp yeni bir sorgu ekranına yapıştırın.
3. Sorguyu çalıştırdığınızda:
    - Veritabanı ve tüm tablolar oluşturulur.
    - Trigger ve Index yapıları kurulur.
    - Örnek veriler (Kadir Papaker, Cristiano Ronaldo vb.) yüklenir.
    - **Stres Testi** otomatik olarak çalışır ve sistemin doğruluğunu raporlar.
    - `C:\Yedek` klasörüne otomatik fiziksel yedek (`.bak`) alınır.

## 📈 Örnek Analiz ve Raporlama

Sistemde hazır bulunan `vw_SiparisOzet` View yapısı ile şu analizler anlık yapılabilir:

```sql
-- Müşteri bazlı toplam ciro analizi
SELECT MusteriAdi, SUM(SatirToplami) AS ToplamHarcama 
FROM vw_SiparisOzet 
GROUP BY MusteriAdi 
ORDER BY ToplamHarcama DESC;

-- Kritik stok seviyesi uyarısı
SELECT ProductName, Stock FROM Products WHERE Stock < 20;
