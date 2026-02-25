
USE master;
GO

-- Varsa eski veritabanını temizle ve yeniden oluştur (Sistemi sıfırlamak için)
IF EXISTS (SELECT name FROM sys.databases WHERE name = N'NovaStoreDB')
BEGIN
    -- Veritabanına bağlı aktif bağlantıları sonlandırır ve veritabanını siler
    ALTER DATABASE NovaStoreDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE NovaStoreDB;
END
GO

-- Yeni veritabanı oluşturuluyor
CREATE DATABASE NovaStoreDB;
GO

USE NovaStoreDB;
GO

-- =============================================
--      --> [BÖLÜM 1: TABLO YAPILARI] <--
-- =============================================

-- Ürünlerin gruplandırılacağı kategoriler tablosu
CREATE TABLE Categories (
    CategoryID   INT PRIMARY KEY IDENTITY(1,1),
    CategoryName NVARCHAR(50) NOT NULL
);

-- Satışa sunulan ürünlerin temel bilgilerini ve anlık stok durumunu tutan tablo
CREATE TABLE Products (
    ProductID    INT PRIMARY KEY IDENTITY(1,1),
    ProductName  NVARCHAR(100) NOT NULL,
    Price        DECIMAL(10,2),
    Stock        INT DEFAULT 0,
    CategoryID   INT,
    -- Kategori silindiğinde ürünlerin sahipsiz kalmaması için ilişki kurulur
    CONSTRAINT FK_Products_Categories FOREIGN KEY (CategoryID) REFERENCES Categories(CategoryID)
);

-- Sisteme kayıtlı müşterilerin iletişim ve lokasyon bilgilerini tutan tablo
CREATE TABLE Customers (
    CustomerID   INT PRIMARY KEY IDENTITY(1,1),
    FullName     NVARCHAR(50),
    City         NVARCHAR(20),
    Email        NVARCHAR(100) UNIQUE -- Aynı e-posta ile birden fazla kayıt engellenir
);

-- Siparişlerin üst bilgilerini (müşteri ve tarih gibi) tutan ana sipariş tablosu
CREATE TABLE Orders (
    OrderID      INT PRIMARY KEY IDENTITY(1,1),
    CustomerID   INT,
    OrderDate    DATETIME DEFAULT GETDATE(),
    TotalAmount  DECIMAL(10,2),
    CONSTRAINT FK_Orders_Customers FOREIGN KEY (CustomerID) REFERENCES Customers(CustomerID)
);

-- Siparişlerin içindeki her bir ürünün miktar ve satış anındaki fiyat bilgisini tutar
CREATE TABLE OrderDetails (
    DetailID     INT PRIMARY KEY IDENTITY(1,1),
    OrderID      INT,
    ProductID    INT,
    Quantity     INT NOT NULL,
    UnitPrice    DECIMAL(10,2), -- Satış anındaki birim fiyat (Fiyat değişimlerinden etkilenmemesi için)
    CONSTRAINT FK_Details_Orders   FOREIGN KEY (OrderID)   REFERENCES Orders(OrderID),
    CONSTRAINT FK_Details_Products FOREIGN KEY (ProductID) REFERENCES Products(ProductID)
);
GO

        --> [LOG TABLOLARI] <--

-- Bu tablolar sistemde yapılan kritik işlemlerin tarihçesini tutmak amacıyla oluşturulmuştur.   

-- Müşteri ekleme veya silme işlemlerini kaydeden log tablosu
CREATE TABLE SilinmeLoglari (
    LogID         INT PRIMARY KEY IDENTITY(1,1), 
    TabloAdi      NVARCHAR(50), 
    SilinenID     INT, 
    SilinenAd     NVARCHAR(100), 
    SilinenSehir  NVARCHAR(50), 
    SilinmeTarihi DATETIME DEFAULT GETDATE(), 
    SilenKullanici NVARCHAR(100) DEFAULT SUSER_NAME()
);

-- Ürün fiyat değişimlerini ve silinen ürünleri takip eden log tablosu
CREATE TABLE UrunLoglari (
    LogID         INT PRIMARY KEY IDENTITY(1,1), 
    IslemTipi     NVARCHAR(20), 
    UrunID        INT, 
    UrunAdi       NVARCHAR(100), 
    EskiFiyat     DECIMAL(18,2), 
    YeniFiyat     DECIMAL(18,2), 
    IslemTarihi   DATETIME DEFAULT GETDATE(), 
    SilenVeyaGuncelleyen NVARCHAR(100) DEFAULT SUSER_NAME()
);

-- Kategori bazlı değişiklikleri ve işlem yapılan bilgisayarı takip eden tablo
CREATE TABLE KategoriLoglari (
    LogID         INT PRIMARY KEY IDENTITY(1,1), 
    IslemTipi     NVARCHAR(20), 
    KategoriID    INT, 
    KategoriAdi   NVARCHAR(100), 
    IslemTarihi   DATETIME DEFAULT GETDATE(), 
    IslemiYapan   NVARCHAR(100) DEFAULT SUSER_NAME(), 
    BilgisayarAdi NVARCHAR(100) DEFAULT HOST_NAME()
);

-- Sipariş süreçlerindeki her türlü hareketi detaylıca saklayan tablo
CREATE TABLE SiparisLoglari (
    LogID         INT PRIMARY KEY IDENTITY(1,1), 
    IslemTipi     NVARCHAR(50), 
    SiparisID     INT, 
    MusteriID     INT, 
    Detay         NVARCHAR(MAX), 
    IslemTarihi   DATETIME DEFAULT GETDATE(), 
    Kullanici     NVARCHAR(100) DEFAULT SUSER_NAME()
);
GO

--> [TETİKLEYİCİLER (TRIGGERLAR)] <--

--> (1: Müşteri eklendiğinde veya silindiğinde çalışan otomatik kayıt mekanizması) <--
CREATE OR ALTER TRIGGER trg_MusteriHareketleri 
ON Customers 
AFTER INSERT, DELETE 
AS
BEGIN
       -- YENİ MÜŞTERİ EKLENDİYSE
    IF EXISTS(SELECT * FROM INSERTED) AND NOT EXISTS(SELECT * FROM DELETED)
        INSERT INTO SilinmeLoglari (TabloAdi, SilinenID, SilinenAd, SilinenSehir)
        SELECT 'Customers', CustomerID, FullName + ' (YENİ MÜŞTERİ EKLENDİ)', City FROM INSERTED;

       -- MÜŞTERİ SİLİNDİYSE
    IF EXISTS(SELECT * FROM DELETED) AND NOT EXISTS(SELECT * FROM INSERTED)
        INSERT INTO SilinmeLoglari (TabloAdi, SilinenID, SilinenAd, SilinenSehir)
        SELECT 'Customers', CustomerID, FullName + ' (MÜŞTERİ SİLİNDİ)', City FROM DELETED;
END;
GO

--> (2: Ürün silindiğinde veya ürün fiyatı güncellendiğinde fiyat farkını kaydeden trigger) <--
CREATE OR ALTER TRIGGER trg_UrunHareketleri 
ON Products 
AFTER DELETE, UPDATE 
AS
BEGIN
    -- Ürün silindiğinde log atar
    IF EXISTS(SELECT * FROM DELETED) AND NOT EXISTS(SELECT * FROM INSERTED)
        INSERT INTO UrunLoglari (IslemTipi, UrunID, UrunAdi, EskiFiyat)
        SELECT 'SILINDI',
            ProductID,
            ProductName,
            Price 
        FROM DELETED;

    -- Sadece fiyat sütunu güncellendiğinde eski ve yeni fiyatı kaydeder
    IF UPDATE(Price)
        INSERT INTO UrunLoglari (IslemTipi, UrunID, UrunAdi, EskiFiyat, YeniFiyat)
        SELECT 'FIYAT_GUNCEL', 
            i.ProductID, 
            i.ProductName, 
            d.Price, --Eski Hali
            i.Price  --Yeni Hali
        FROM INSERTED i JOIN DELETED d ON i.ProductID = d.ProductID;
END;
GO

--> -- (3: Kategoriler üzerinde yapılan ekleme/silme işlemlerini takip eden trigger) <--
CREATE OR ALTER TRIGGER trg_KategoriHareketleri
ON Categories
AFTER INSERT, DELETE
AS
BEGIN
    IF EXISTS (SELECT * FROM INSERTED) AND NOT EXISTS (SELECT * FROM DELETED)
        INSERT INTO KategoriLoglari (IslemTipi, KategoriID, KategoriAdi)
        SELECT 'YENI_EKLEME', CategoryID, CategoryName FROM INSERTED;

    IF EXISTS (SELECT * FROM DELETED) AND NOT EXISTS (SELECT * FROM INSERTED)
        INSERT INTO KategoriLoglari (IslemTipi, KategoriID, KategoriAdi)
        SELECT 'SILINDI', CategoryID, CategoryName FROM DELETED;
END;
GO

--> (4: Sipariş Detay Hareketleri: Stok Kontrolü ve Otomatik Stok Güncelleme) <--
CREATE OR ALTER TRIGGER trg_SiparisDetayHareketleri 
ON OrderDetails 
AFTER INSERT, DELETE, UPDATE 
AS
BEGIN
    SET NOCOUNT ON;

    -- 1. YENİ ÜRÜN EKLENDİĞİNDE (INSERT)
    IF EXISTS(SELECT * FROM INSERTED) AND NOT EXISTS(SELECT * FROM DELETED)
    BEGIN
        -- Stok yeterlilik kontrolü
        IF EXISTS (SELECT 1 FROM Products P JOIN INSERTED I ON P.ProductID = I.ProductID WHERE P.Stock < I.Quantity)
        BEGIN
            RAISERROR ('HATA: Yetersiz stok!', 16, 1);
            ROLLBACK TRANSACTION; RETURN;
        END

        -- Satış anındaki güncel ürün fiyatını detaya yazar
        UPDATE OD SET OD.UnitPrice = P.Price FROM OrderDetails OD 
        JOIN INSERTED I ON OD.DetailID = I.DetailID JOIN Products P ON I.ProductID = P.ProductID;

        -- Ürün tablosundan stok düşer
        UPDATE P SET P.Stock = P.Stock - I.Quantity FROM Products P JOIN INSERTED I ON P.ProductID = I.ProductID;

        INSERT INTO SiparisLoglari (IslemTipi, SiparisID, MusteriID, Detay)
        SELECT 'YENI_URUN_EKLENDI', I.OrderID, O.CustomerID, 
               'Ürün ID: ' + CAST(I.ProductID AS NVARCHAR) + ' | Adet: ' + CAST(I.Quantity AS NVARCHAR)
        FROM INSERTED I
        JOIN Orders O ON I.OrderID = O.OrderID;
    END

    -- 2. ÜRÜN SİPARİŞTEN SİLİNDİĞİNDE (DELETE)
    IF EXISTS(SELECT * FROM DELETED) AND NOT EXISTS(SELECT * FROM INSERTED)
    BEGIN
        -- Sipariş iptal edildiğinde stoğu geri iade eder
        UPDATE P SET P.Stock = P.Stock + D.Quantity FROM Products P JOIN DELETED D ON P.ProductID = D.ProductID;

        INSERT INTO SiparisLoglari (IslemTipi, SiparisID, MusteriID, Detay)
        SELECT 'URUN_IPTAL_EDILDI', D.OrderID, O.CustomerID, 
               'Silinen Ürün ID: ' + CAST(D.ProductID AS NVARCHAR) + ' | Giden Adet: ' + CAST(D.Quantity AS NVARCHAR)
        FROM DELETED D
        JOIN Orders O ON D.OrderID = O.OrderID;
    END

    -- 3. ADET GÜNCELLEME YAPILDIĞINDA (UPDATE)
    IF EXISTS(SELECT * FROM INSERTED) AND EXISTS(SELECT * FROM DELETED) AND UPDATE(Quantity)
    BEGIN
        
        -- Güncelleme sonrası stok kontrolü (Eski stok geri alınıp yeni miktar düşülür mantığı).
        IF EXISTS (SELECT 1 FROM Products P JOIN INSERTED I ON P.ProductID = I.ProductID JOIN DELETED D ON I.DetailID = D.DetailID
            WHERE (P.Stock + D.Quantity) < I.Quantity)
        BEGIN
            RAISERROR ('HATA: Stok yetersiz!', 16, 1);
            ROLLBACK TRANSACTION; RETURN;
        END

        -- Stok farkını hesaplayıp ürün tablosuna yansıtır
        UPDATE P SET P.Stock = P.Stock + (D.Quantity - I.Quantity) 
        FROM Products P
        JOIN INSERTED I ON P.ProductID = I.ProductID 
        JOIN DELETED D ON I.DetailID = D.DetailID;

        INSERT INTO SiparisLoglari (IslemTipi, SiparisID, MusteriID, Detay)
        SELECT 'ADET_GUNCEL', I.OrderID, O.CustomerID,
               'Ürün ID: ' + CAST(I.ProductID AS NVARCHAR) + ' | Eski: ' + CAST(D.Quantity AS NVARCHAR) + ' | Yeni: ' + CAST(I.Quantity AS NVARCHAR)
        FROM INSERTED I 
        JOIN DELETED D ON I.DetailID = D.DetailID
        JOIN Orders O ON I.OrderID = O.OrderID;
    END
END;
GO

-- =============================================
          --> [BÖLÜM 2: Veri Girişi] <--
-- =============================================


--> 5 Farklı kategori ekleme <--
INSERT INTO Categories (CategoryName) VALUES 
(N'Teknoloji & Yazılım'),
(N'Outdoor & Kamp'),
(N'Mutfak Gereçleri'), 
(N'Spor & Fitness'),
(N'Kişisel Bakım');

--> 6 Farklı müşteri ekleme <--
INSERT INTO Customers (FullName, City, Email) VALUES 
(N'Kadir Papaker', 'Ankara', 'kadir@email.com'), 
(N'Emre Papaker', 'Muğla', 'emre@email.com'),
(N'Emine Papaker', 'İstanbul', 'emine@email.com'), 
(N'Mustafa Papaker', 'Erzurum', 'mustafa@email.com'),
(N'Cristiano Ronaldo', 'Rize', 'ronaldo@email.com'), 
(N'Zeynep Bastık', 'İstanbul', 'zeynep@email.com');



-- Teknoloji & Yazılım ürünleri <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Bluetooth Kulaklık', 2450.00, 20, 1),
(N'Akıllı Saat', 5200.00, 15, 1),
(N'Taşınabilir SSD 1TB', 3100.00, 10, 1),
(N'Oyuncu Mouse', 1200.00, 30, 1),
(N'Mekanik Klavye', 2800.00, 12, 1),
(N'Webcam 1080p', 1500.00, 25, 1),
(N'Laptop Soğutucu', 650.00, 50, 1),
(N'USB-C Hub Adaptör', 850.00, 40, 1),
(N'Tablet Kalemi', 1900.00, 18, 1),
(N'Monitör Kolu', 2200.00, 8, 1),
(N'Akıllı Priz', 450.00, 100, 1),
(N'Wi-Fi Güçlendirici', 1100.00, 22, 1);

--> Outdoor & Kamp ürünleri <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Kamp Ocağı', 850.00, 30, 2),
(N'Uyku Tulumu -10C', 2100.00, 12, 2),
(N'2 Kişilik Çadır', 4500.00, 5, 2),
(N'Kamp Sandalyesi', 750.00, 40, 2),
(N'Termos 1.2L', 1400.00, 15, 2),
(N'Kafa Lambası', 450.00, 60, 2),
(N'Kamp Baltası', 950.00, 10, 2),
(N'Hamak', 600.00, 25, 2),
(N'Su Geçirmez Sırt Çantası', 2800.00, 14, 2),
(N'Portatif Masa', 1250.00, 9, 2),
(N'Yürüyüş Batonu', 1100.00, 20, 2),
(N'Kamp Mutfağı Seti', 1800.00, 7, 2);

--> Mutfak Araç Gereçleri ürünleri <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Filtre Kahve Makinesi', 3500.00, 8, 3),
(N'Elektrikli Meyve Sıkacağı', 1950.00, 14, 3),
(N'Airfryer XXL', 6200.00, 10, 3),
(N'Döküm Izgara Tava', 1450.00, 20, 3),
(N'Bıçak Seti 6lı', 2100.00, 15, 3),
(N'Süt Köpürtücü', 350.00, 50, 3),
(N'Ekmek Kızartma Makinesi', 1250.00, 18, 3),
(N'Mutfak Tartısı', 400.00, 45, 3),
(N'Çelik Kettle', 1600.00, 25, 3),
(N'Blender Seti', 2850.00, 12, 3),
(N'Baharat Öğütücü', 550.00, 35, 3),
(N'Waffle Makinesi', 1750.00, 6, 3);

--> Spor & Fitness <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Dumbbell Seti 20kg', 2800.00, 25, 4),
(N'Yoga Matı 6mm', 550.00, 100, 4),
(N'Protein Tozu 2kg', 1450.00, 40, 4),
(N'Direnç Lastiği Seti', 350.00, 80, 4),
(N'Ağırlık Sehpası', 3200.00, 5, 4),
(N'Barfiks Çubuğu', 750.00, 20, 4),
(N'Kettlebell 12kg', 1100.00, 15, 4),
(N'Atlama İpi', 150.00, 150, 4),
(N'Pilates Topu', 450.00, 30, 4),
(N'Boks Eldiveni', 1250.00, 12, 4), 
(N'Shaker Karıştırıcı', 200.00, 200, 4),
(N'Egzersiz Tekerleği', 300.00, 50, 4);

--> Kişisel Bakım <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Sakal Şekillendirici', 1200.00, 18, 5),
(N'Cilt Bakım Seti', 950.00, 22, 5),
(N'Elektrikli Diş Fırçası', 2300.00, 30, 5),
(N'Saç Kurutma Makinesi', 1850.00, 15, 5),
(N'Yüz Temizleme Cihazı', 1100.00, 25, 5),
(N'Epilatör', 2600.00, 10, 5),
(N'Tıraş Makinesi Islak/Kuru', 3400.00, 12, 5),
(N'Manikür Seti', 450.00, 40, 5),
(N'Saç Düzleştirici', 1650.00, 20, 5),
(N'Güneş Kremi', 550.00, 80, 5),
(N'Parfüm 100ml', 4200.00, 14, 5),
(N'Vücut Losyonu', 350.00, 60, 5);

--> 10 Adet Farklı Sipariş Oluşturma <--

INSERT INTO Orders (CustomerID, OrderDate, TotalAmount) VALUES 
(1, '2026-02-10', 3700.00), -- Kadir Papaker
(2, '2026-02-11', 4500.00), -- Emre Papaker
(3, '2026-02-12', 1250.00), -- Emine Papaker
(4, '2026-02-13', 5200.00), -- Mustafa Papaker
(5, '2026-02-14', 15000.00),-- Cristiano Ronaldo
(6, '2026-02-15', 2300.00), -- Zeynep Bastık
(1, '2026-02-16', 3100.00), -- Kadir (Tekrar geldi)
(5, '2026-02-17', 550.00),  -- Ronaldo (Ufak bir ekleme yaptı)
(2, '2026-02-18', 6200.00), -- Emre (Tekrar geldi)
(4, '2026-02-19', 2800.00); -- Mustafa (Tekrar geldi)
GO

--> Sipariş Detaylarını Girme (Sepet İçerikleri) <--

INSERT INTO OrderDetails (OrderID, ProductID, Quantity) VALUES 
(1, 1, 1), (1, 4, 1),   -- Kadir: Kulaklık + Mouse
(2, 27, 1),              -- Emre: Airfryer XXL
(3, 38, 2),              -- Emine: Yoga Matı (2 adet)
(4, 2, 1),               -- Mustafa: Akıllı Saat
(5, 49, 1), (5, 55, 1),  -- Ronaldo: Sakal Şekillendirici + Parfüm
(6, 51, 1),              -- Zeynep: Elektrikli Diş Fırçası
(7, 3, 1),               -- Kadir: SSD 1TB
(8, 44, 3),              -- Ronaldo: Atlama İpi (Antrenman için 3 tane)
(9, 27, 1),              -- Emre: Bir Airfryer daha (Hediye herhalde)
(10, 37, 1);             -- Mustafa: Dumbbell Seti
GO

-- =============================================
        --> [BÖLÜM 3: ANALİZ SORGULARI] <--
-- =============================================

--> Stok miktarı 20'den az olan ürünlerin adını ve stok miktarını, stok miktarına göre "AZALAN" sırada listeleme <--

SELECT ProductName, Stock
FROM Products
WHERE Stock < 20
ORDER BY Stock DESC;

--> Hangi müşteri, hangi tarihte sipariş vermiş? Sonuçta Müşteri Adı, Şehir, Sipariş Tarihi ve Toplam Tutar gözüksün. <--

SELECT 
    C.FullName AS [Müşteri Adı], 
    C.City AS [Şehir], 
    O.OrderDate AS [Sipariş Tarihi], 
    O.TotalAmount AS [Toplam Tutar]
FROM Customers C
INNER JOIN Orders O ON C.CustomerID = O.CustomerID
ORDER BY O.OrderDate DESC;

-->  "Kadir PAPAKER" isimli müşterinin aldığı ürünlerin isimlerini, fiyatlarını ve kategorilerini listeleme. <--

SELECT 
    C.FullName AS [Müşteri],
    P.ProductName AS [Ürün Adı],
    P.Price AS [Birim Fiyat],
    Cat.CategoryName AS [Kategori]
FROM Customers C
JOIN Orders O ON C.CustomerID = O.CustomerID
JOIN OrderDetails OD ON O.OrderID = OD.OrderID
JOIN Products P ON OD.ProductID = P.ProductID
JOIN Categories Cat ON P.CategoryID = Cat.CategoryID
WHERE C.FullName = N'Kadir Papaker';

--> Hangi kategoride toplam kaç adet ürünümüz var? <--

SELECT 
    C.CategoryName AS [Kategori Adı], 
    COUNT(P.ProductID) AS [Ürün Sayısı]
FROM Categories C
LEFT JOIN Products P ON C.CategoryID = P.CategoryID
GROUP BY C.CategoryName
ORDER BY [Ürün Sayısı] DESC;

--> Her müşterinin şirkete kazandırdığı toplam ciro nedir? En çok harcama yapan müşteriden en aza doğru sıralama <--
  
SELECT 
    C.FullName AS [Müşteri Adı], 
    SUM(O.TotalAmount) AS [Toplam Ciro]
FROM Customers C
INNER JOIN Orders O ON C.CustomerID = O.CustomerID
GROUP BY C.FullName
ORDER BY [Toplam Ciro] DESC;  

--> Bugünün tarihine göre, siparişlerin üzerinden kaç gün geçtiğini hesaplayan bir sorgu <--

SELECT 
    O.OrderID AS [Sipariş No],
    C.FullName AS [Müşteri],
    O.OrderDate AS [Sipariş Tarihi],
    GETDATE() AS [Bugünün Tarihi],
    DATEDIFF(DAY, O.OrderDate, GETDATE()) AS [Geçen Gün Sayısı]
FROM Orders O
JOIN Customers C ON O.CustomerID = C.CustomerID
ORDER BY [Geçen Gün Sayısı] DESC;
GO

-- ================================================================
--      --> [BÖLÜM 4: İleri Seviye Veri Tabanı Nesneleri] <--
-- ================================================================

-- =============================================
--      --> [EK: PERFORMANS İNDEKSLERİ] <--
-- =============================================

-- Müşteri aramalarını (isimle arama) hızlandırır
CREATE INDEX IX_Customers_FullName ON Customers(FullName);

-- Siparişleri tarihe göre süzmeyi ve raporlamayı hızlandırır
CREATE INDEX IX_Orders_OrderDate ON Orders(OrderDate);

-- Ürünlerin kategoriye göre listelenmesini hızlandırır
CREATE INDEX IX_Products_CategoryID ON Products(CategoryID);

-- Sipariş detaylarında ürün ve sipariş bazlı sorguları optimize eder
CREATE INDEX IX_OrderDetails_OrderID ON OrderDetails(OrderID);
CREATE INDEX IX_OrderDetails_ProductID ON OrderDetails(ProductID);
GO

--> View (Görünüm) Oluşturma <--
CREATE OR ALTER VIEW vw_SiparisOzet AS
SELECT 
    C.FullName AS MusteriAdi, 
    O.OrderDate AS SiparisTarihi, 
    P.ProductName AS UrunAdi, 
    OD.Quantity AS Adet, 
    OD.UnitPrice AS BirimFiyat, 
    (OD.Quantity * OD.UnitPrice) AS SatirToplami 
FROM Customers C 
JOIN Orders O ON C.CustomerID = O.CustomerID 
JOIN OrderDetails OD ON O.OrderID = OD.OrderID 
JOIN Products P ON OD.ProductID = P.ProductID;
GO

--> View kontrolü tüm liste için
SELECT * FROM vw_SiparisOzet;

--> Sadece Kadir Papaker'in özetini görmek için
SELECT * FROM vw_SiparisOzet WHERE MusteriAdi = N'Kadir Papaker';

-- ================================================================
--      --> [BÖLÜM 5: FULL SİSTEM STRES TESTİ] <--
-- ================================================================
PRINT '>>> FULL SISTEM TESTI BASLATILDI...';

DECLARE @TestSiparisID INT;
DECLARE @TestProductID INT = 1; -- Bluetooth Kulaklık

--> Müşteri, Kategori ve Fiyat Güncelleme Testi <--
INSERT INTO Categories (CategoryName) VALUES (N'Yazılım Test');
INSERT INTO Customers (FullName, City, Email) VALUES (N'Tester Ali', 'Bursa', 'tester@ali.com');
UPDATE Products SET Price = Price + 10 WHERE ProductID = @TestProductID;

--> Sipariş Mekanizması Testi <--
INSERT INTO Orders (CustomerID, TotalAmount) VALUES ((SELECT TOP 1 CustomerID FROM Customers WHERE Email = 'tester@ali.com'), 0);
SET @TestSiparisID = SCOPE_IDENTITY();

--> TEST A: Ürün Ekleme (Stok Düşmeli) <--
INSERT INTO OrderDetails (OrderID, ProductID, Quantity) VALUES (@TestSiparisID, @TestProductID, 2);

--> TEST B: Adet Güncelleme (Stok Farkı Yansımalı) <--
UPDATE OrderDetails SET Quantity = 5 WHERE OrderID = @TestSiparisID AND ProductID = @TestProductID;

--> TEST C: Stok Koruma (Hata Vermeli) <--
BEGIN TRY
    PRINT '--> [NEGATIF TEST] Stok limiti asiliyor...';
    INSERT INTO OrderDetails (OrderID, ProductID, Quantity) VALUES (@TestSiparisID, @TestProductID, 9999);
END TRY
BEGIN CATCH
    PRINT '--> [BASARILI] Stok korumasi devreye girdi: ' + ERROR_MESSAGE();
END CATCH

-- Test verilerinin temizlenmesi (Delete triggerlarını tetikler)
DELETE FROM OrderDetails WHERE OrderID = @TestSiparisID;
DELETE FROM Orders WHERE OrderID = @TestSiparisID;
DELETE FROM Customers WHERE Email = 'tester@ali.com';
DELETE FROM Categories WHERE CategoryName = N'Yazılım Test';

PRINT '>>> TEST TAMAMLANDI.';
GO

-- ================================================================
--      --> [BÖLÜM 6: TESTLERİN SONUÇLARI] <--
-- ================================================================
-- Test süreci sonrası logların doğrulanması raporu.

PRINT '>>> RAPORLAMA BASLATILDI: Her tabloyu ayrı kontrol ediniz...';

--> MÜŞTERİ LOGLARI KONTROLÜ (trg_MusteriHareketleri) <--
-- Hem ekleme hem silme logu burada görünmeli.
SELECT 
    'Müşteri Trigger' AS [Durum],
    SilinenAd AS [İşlem Detayı], 
    SilinenSehir AS [Şehir], 
    SilinmeTarihi AS [Tarih],
    SilenKullanici AS [Yapan]
FROM SilinmeLoglari 
WHERE SilinenAd LIKE '%Tester Ali%'
ORDER BY SilinmeTarihi ASC;

--> KATEGORİ LOGLARI KONTROLÜ (trg_KategoriHareketleri) <--
-- 'Yazılım Test' kategorisinin eklenme ve silinme kaydı.
SELECT 
    'Kategori Trigger' AS [Durum],
    IslemTipi, 
    KategoriAdi, 
    IslemTarihi, 
    IslemiYapan, 
    BilgisayarAdi
FROM KategoriLoglari 
WHERE KategoriAdi = N'Yazılım Test'
ORDER BY IslemTarihi ASC;

--> ÜRÜN VE FİYAT LOGLARI KONTROLÜ (trg_UrunHareketleri) <--
-- Fiyat artışının eski/yeni farkı burada net görünmeli.
SELECT 
    'Ürün Fiyat Trigger' AS [Durum],
    UrunAdi, 
    EskiFiyat, 
    YeniFiyat, 
    (YeniFiyat - EskiFiyat) AS [Fark],
    IslemTarihi
FROM UrunLoglari 
WHERE UrunID = 1 
ORDER BY IslemTarihi DESC;

--> SİPARİŞ VE STOK HAREKETLERİ (trg_SiparisDetayHareketleri) <--
SELECT 
    'Sipariş Trigger' AS [Durum],
    IslemTipi, 
    MusteriID,
    Detay AS [Yapılan İşlem], 
    IslemTarihi, 
    Kullanici
FROM SiparisLoglari 
WHERE Detay LIKE '%Ürün ID: 1%'
ORDER BY IslemTarihi ASC;

--> NİHAİ STOK KORUMA KONTROLÜ <--
-- Nihai stok güvenliği denetimi (Stok başlangıç değerine dönmüş olmalı)
SELECT 
    'STOK GÜVENLİK KONTROLÜ' AS [Analiz],
    ProductName AS [Ürün], 
    Stock AS [Son Stok], 
    CASE WHEN Stock = 20 THEN 'TAM PUAN: Stok Korundu' ELSE 'HATA: Stok Kayması Var' END AS [Sonuç]
FROM Products 
WHERE ProductID = 1;

PRINT '>>> RAPORLAMA TAMAMLANDI: Toplam 5 Tablo Listelenmiştir.';
GO


-- =============================================
      --> [BÖLÜM 7: GÜVENLİK VE YEDEKLEME] <--
-- =============================================

-- Veritabanı yedeğinin fiziksel diske alınması işlemi
BACKUP DATABASE NovaStoreDB 
TO DISK = 'C:\Yedek\NovaStoreDB_Yedek.bak' 
WITH FORMAT, 
     STATS = 10;
GO



