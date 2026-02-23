# NovaStoreDB---E-Ticaret-Veritaban-Projesi

## 📊 Veritabanı Şeması
![NovaStoreDB Şeması](https://github.com/kadirppkr53/NovaStoreDB---E-Ticaret-Veritaban-Projesi/blob/main/Ads%C4%B1z.png?raw=true)

# 🚀 NovaStoreDB - SQL Server E-Ticaret Database Project

Bu proje, bir e-ticaret platformunun uçtan uca veritabanı mimarisini, otomasyon süreçlerini ve raporlama altyapısını içermektedir. Proje kapsamında müşteri yönetimi, stok takibi ve sipariş döngüsü simüle edilmiştir.

## 🛠️ Teknik Özellikler ve Mimari
Proje sadece tablo oluşturmaktan ibaret olmayıp, veritabanı seviyesinde iş mantığı (Business Logic) barındırmaktadır:

- **Otomatik Loglama (Triggers):** - `Customers`, `Products` ve `OrderDetails` tablolarında yapılan her türlü değişiklik (Ekleme, Silme, Güncelleme) özel tetikleyicilerle log tablolarına kaydedilir.
- **İlişkisel Veri Modeli:** - Veri bütünlüğü için `Primary Key` ve `Foreign Key` ilişkileri titizlikle kurulmuştur.
- **Raporlama Katmanı (Views):** - Karmaşık JOIN sorguları ile oluşturulan View yapıları sayesinde hızlı sipariş özetleri alınabilmektedir.
- **Gelişmiş Analiz Sorguları:** - Müşteri ciroları, stok uyarı sistemleri ve zaman bazlı sipariş analizleri mevcuttur.

## 📂 Tablo Yapısı
- **Categories & Products:** Ürün ve kategori hiyerarşisi.
- **Customers:** Müşteri bilgileri ve şehir bazlı gruplandırma.
- **Orders & OrderDetails:** Sipariş başlıkları ve sepet detayları.
- **Log Tabloları:** Tüm sistem hareketlerinin tarihçesi.

## 🚀 Nasıl Çalıştırılır?
1. SQL Server Management Studio (SSMS) uygulamasını açın.
2. `NovaStoreDB_Full_Script.sql` dosyasındaki kodları kopyalayıp yeni bir query ekranına yapıştırın.
3. Sorguyu çalıştırdığınızda veritabanı, tablolar, triggerlar ve örnek veriler otomatik olarak oluşacaktır.

## 📝 Örnek Sorgu Senaryoları
Proje içerisinde aşağıdaki sorulara yanıt veren hazır sorgular bulunmaktadır:
- En çok harcama yapan müşteriler kimler?
- Stok miktarı kritik seviyeye düşen ürünler hangileri?
- Hangi kategori daha fazla ciro getiriyor?
