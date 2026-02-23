CREATE DATABASE NovaStoreDB

USE NovaStoreDB;
GO

--> [BÖLÜM 1: Veri Tabaný Tasarýmý]

CREATE TABLE Categories(
	CategoryID INT PRIMARY KEY IDENTITY(1,1),
	CategoryName NVARCHAR(50) NOT NULL,
);
GO

CREATE TABLE Products(
	ProductID INT PRIMARY KEY IDENTITY(1,1),
	ProductName NVARCHAR(100) NOT NULL,
	Price DECIMAL(10,2),
	Stock INT DEFAULT 0,
	CategoryID INT,
	CONSTRAINT FK_Products_Categories FOREIGN KEY (CategoryID) 
        REFERENCES Categories(CategoryID) -- Kategoriler tablosuna baðladýk
);
GO

CREATE TABLE Customers (
    CustomerID INT PRIMARY KEY IDENTITY(1,1),
    FullName NVARCHAR(50),
    City NVARCHAR(20),
    Email NVARCHAR(100) UNIQUE -- Ayný mail adresiyle ikinci kiþi kayýt olamaz
);
GO

CREATE TABLE Orders (
    OrderID INT PRIMARY KEY IDENTITY(1,1),
    CustomerID INT,
    OrderDate DATETIME DEFAULT GETDATE(), -- Kayýt anýndaki tarih/saati otomatik alýr
    TotalAmount DECIMAL(10,2),
    CONSTRAINT FK_Orders_Customers FOREIGN KEY (CustomerID) 
        REFERENCES Customers(CustomerID)
);
GO

CREATE TABLE OrderDetails (
    DetailID INT PRIMARY KEY IDENTITY(1,1),
    OrderID INT,
    ProductID INT,
    Quantity INT,
    CONSTRAINT FK_Details_Orders FOREIGN KEY (OrderID) REFERENCES Orders(OrderID),
    CONSTRAINT FK_Details_Products FOREIGN KEY (ProductID) REFERENCES Products(ProductID)
);
GO

USE NovaStoreDB;
GO

--> [Log Tablolarý] <--

CREATE TABLE SilinmeLoglari (
    LogID INT PRIMARY KEY IDENTITY(1,1),
    TabloAdi NVARCHAR(50),
    SilinenID INT,
    SilinenAd NVARCHAR(100), 
    SilinenSehir NVARCHAR(50),
    SilinmeTarihi DATETIME DEFAULT GETDATE(),
    SilenKullanici NVARCHAR(100) DEFAULT SUSER_NAME() 
);
GO

CREATE TABLE UrunLoglari (
    LogID INT PRIMARY KEY IDENTITY(1,1),
    IslemTipi NVARCHAR(20),    
    UrunID INT,
    UrunAdi NVARCHAR(100),
    EskiFiyat DECIMAL(18,2),   
    YeniFiyat DECIMAL(18,2),   
    IslemTarihi DATETIME DEFAULT GETDATE(),
    SilenVeyaGuncelleyen NVARCHAR(100) DEFAULT SUSER_NAME()
);
GO

CREATE TABLE KategoriLoglari (
    LogID INT PRIMARY KEY IDENTITY(1,1),
    IslemTipi NVARCHAR(20),      -- 'YENI_EKLEME' veya 'SILINDI'
    KategoriID INT,
    KategoriAdi NVARCHAR(100),
    IslemTarihi DATETIME DEFAULT GETDATE(),
    IslemiYapan NVARCHAR(100) DEFAULT SUSER_NAME(), -- SQL'de oturum açan kullanýcý
    BilgisayarAdi NVARCHAR(100) DEFAULT HOST_NAME() -- Hangi bilgisayardan yapýldý?
);
GO

CREATE TABLE SiparisLoglari (
    LogID INT PRIMARY KEY IDENTITY(1,1),
    IslemTipi NVARCHAR(50), -- 'YENI_SIPARIS', 'SIPARIS_IPTAL', 'ADET_GUNCELLEME'
    SiparisID INT,
    MusteriID INT,
    Detay NVARCHAR(MAX),
    IslemTarihi DATETIME DEFAULT GETDATE(),
    Kullanici NVARCHAR(100) DEFAULT SUSER_NAME()
);
GO

--> [TRIGGER] <--

--> Müþteri güncellenince çalýþan trigger <--
CREATE OR ALTER TRIGGER trg_MusteriHareketleri
ON Customers
AFTER INSERT, DELETE -- Hem ekleme hem silmede uyan diyoruz
AS
BEGIN
    -- YENÝ MÜÞTERÝ EKLENDÝYSE
    IF EXISTS(SELECT * FROM INSERTED) AND NOT EXISTS(SELECT * FROM DELETED)
    BEGIN
        INSERT INTO SilinmeLoglari (TabloAdi, SilinenID, SilinenAd, SilinenSehir)
        SELECT 
            'Customers', 
            CustomerID, 
            FullName + ' (YENÝ MÜÞTERÝ EKLENDÝ)', -- Detay kýsmýna not düþtük
            City
        FROM INSERTED;
    END

    -- MÜÞTERÝ SÝLÝNDÝYSE
    IF EXISTS(SELECT * FROM DELETED) AND NOT EXISTS(SELECT * FROM INSERTED)
    BEGIN
        INSERT INTO SilinmeLoglari (TabloAdi, SilinenID, SilinenAd, SilinenSehir)
        SELECT 
            'Customers', 
            CustomerID, 
            FullName + ' (MÜÞTERÝ SÝLÝNDÝ)', 
            City
        FROM DELETED;
    END
END;
GO

--> [Log tablosu testi] <--
INSERT INTO Customers (FullName, Email, City)

VALUES (N'Arda Güler', 'arda@realmadrid.com', 'Madrid');
SELECT * FROM SilinmeLoglari;

DELETE FROM Customers WHERE FullName = N'Arda Güler';
SELECT * FROM SilinmeLoglari;


--> Ürün güncellendiðine çalýþan trigger <--
CREATE OR ALTER TRIGGER trg_UrunHareketleri
ON Products
AFTER DELETE, UPDATE
AS
BEGIN
    -- ÜRÜN SÝLÝNDÝYSE
    IF EXISTS(SELECT * FROM DELETED) AND NOT EXISTS(SELECT * FROM INSERTED)
    BEGIN
        INSERT INTO UrunLoglari (IslemTipi, UrunID, UrunAdi, EskiFiyat)
        SELECT 'SILINDI', ProductID, ProductName, Price 
        FROM DELETED;
    END

    -- FÝYAT GÜNCELLENDÝYSE
    IF EXISTS(SELECT * FROM INSERTED) AND EXISTS(SELECT * FROM DELETED)
    BEGIN
        -- Sadece fiyat kolonu deðiþtiyse log atmasýný garanti ediyoruz
        IF UPDATE(Price)
        BEGIN
            INSERT INTO UrunLoglari (IslemTipi, UrunID, UrunAdi, EskiFiyat, YeniFiyat)
            SELECT 
                'FIYAT_GUNCEL',
                i.ProductID,
                i.ProductName,
                d.Price, -- Eski hali
                i.Price  -- Yeni hali
            FROM INSERTED i
            JOIN DELETED d ON i.ProductID = d.ProductID;
        END
    END
END;
GO

UPDATE Products 
SET Price = 1950.00 
WHERE ProductID = 1;

--> ÜrünLogTablosu testi <--
SELECT * FROM UrunLoglari WHERE IslemTipi = 'FIYAT_GUNCEL';

DELETE FROM Products WHERE ProductID = 60;

-- Þimdi silinen ürünün loguna bakalým
SELECT * FROM UrunLoglari WHERE IslemTipi = 'SILINDI';


--> Kategori güncellendiðinde çalýþan trigger <--
CREATE OR ALTER TRIGGER trg_KategoriHareketleri
ON Categories
AFTER INSERT, DELETE -- Hem eklemede hem silmede çalýþ dedik
AS
BEGIN
    -- 1. EÐER EKLEME YAPILDIYSA
    IF EXISTS (SELECT * FROM INSERTED) AND NOT EXISTS (SELECT * FROM DELETED)
    BEGIN
        INSERT INTO KategoriLoglari (IslemTipi, KategoriID, KategoriAdi)
        SELECT 'YENI_EKLEME', CategoryID, CategoryName FROM INSERTED;
    END

    -- 2. EÐER SÝLME YAPILDIYSA
    IF EXISTS (SELECT * FROM DELETED) AND NOT EXISTS (SELECT * FROM INSERTED)
    BEGIN
        INSERT INTO KategoriLoglari (IslemTipi, KategoriID, KategoriAdi)
        SELECT 'SILINDI', CategoryID, CategoryName FROM DELETED;
    END
END;
GO

--> Sipariþ güncellemesi olduðunda çalýþan trigger <--
CREATE OR ALTER TRIGGER trg_SiparisDetayHareketleri
ON OrderDetails
AFTER INSERT, DELETE, UPDATE
AS
BEGIN
    SET NOCOUNT ON; -- Performans için gereksiz mesajlarý kapatýr

    -- 1. YENÝ ÜRÜN/SÝPARÝÞ EKLENDÝYSE
    IF EXISTS(SELECT * FROM INSERTED) AND NOT EXISTS(SELECT * FROM DELETED)
    BEGIN
        INSERT INTO SiparisLoglari (IslemTipi, SiparisID, Detay)
        SELECT 
            'YENI_URUN_EKLENDI', 
            OrderID, 
            'Ürün ID: ' + CAST(ProductID AS NVARCHAR) + ' | Adet: ' + CAST(Quantity AS NVARCHAR)
        FROM INSERTED;
    END

    -- 2. ÜRÜN SÝPARÝÞTEN SÝLÝNDÝYSE (ÝPTAL)
    IF EXISTS(SELECT * FROM DELETED) AND NOT EXISTS(SELECT * FROM INSERTED)
    BEGIN
        INSERT INTO SiparisLoglari (IslemTipi, SiparisID, Detay)
        SELECT 
            'URUN_IPTAL_EDILDI', 
            OrderID, 
            'Silinen Ürün ID: ' + CAST(ProductID AS NVARCHAR) + ' | Giden Adet: ' + CAST(Quantity AS NVARCHAR)
        FROM DELETED;
    END

    -- 3. ADET GÜNCELLEME YAPILDIYSE
    IF EXISTS(SELECT * FROM INSERTED) AND EXISTS(SELECT * FROM DELETED)
    BEGIN
        IF UPDATE(Quantity)
        BEGIN
            INSERT INTO SiparisLoglari (IslemTipi, SiparisID, Detay)
            SELECT 
                'ADET_GUNCELLEME',
                i.OrderID,
                'Ürün ID: ' + CAST(i.ProductID AS NVARCHAR) + 
                ' | Eski Adet: ' + CAST(d.Quantity AS NVARCHAR) + 
                ' | Yeni Adet: ' + CAST(i.Quantity AS NVARCHAR)
            FROM INSERTED i
            -- Hatalý olan OrderDetailID yerine OrderID ve ProductID ile baðlýyoruz:
            JOIN DELETED d ON i.OrderID = d.OrderID AND i.ProductID = d.ProductID;
        END
    END
END;
GO

--> Test <--
DELETE FROM OrderDetails WHERE OrderID = 1 AND ProductID = 10;
INSERT INTO OrderDetails (OrderID, ProductID, Quantity) 
VALUES (1, 2, 5);

SELECT * FROM SiparisLoglari ORDER BY IslemTarihi DESC;

--> [BÖLÜM 2: Veri Giriþi] <--

--> 5 Farklý kategori ekleme <--
INSERT INTO Categories (CategoryName) VALUES 
(N'Teknoloji & Yazýlým'), 
(N'Outdoor & Kamp'), 
(N'Mutfak Gereçleri'), 
(N'Spor & Fitness'), 
(N'Kiþisel Bakým');

--> 6 Farklý müþteri ekleme <--

INSERT INTO Customers (FullName, City, Email) VALUES 
(N'Kadir Papaker', 'Ankara', 'kadir@email.com'),
(N'Emre Papaker', 'Muðla', 'emre@email.com'),
(N'Emine Papaker', 'Ýstanbul', 'emine@email.com'),
(N'Mustafa Papaker', 'Erzurum', 'mustafa@email.com'),
(N'Cristiano Ronaldo', 'Rize', 'ronaldo@email.com'),
(N'Zeynep Bastýk', 'Ýstanbul', 'zeynep@email.com');

-- Teknoloji & Yazýlým ürünleri <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Bluetooth Kulaklýk', 2450.00, 20, 1), (N'Akýllý Saat', 5200.00, 15, 1),
(N'Taþýnabilir SSD 1TB', 3100.00, 10, 1), (N'Oyuncu Mouse', 1200.00, 30, 1),
(N'Mekanik Klavye', 2800.00, 12, 1), (N'Webcam 1080p', 1500.00, 25, 1),
(N'Laptop Soðutucu', 650.00, 50, 1), (N'USB-C Hub Adaptör', 850.00, 40, 1),
(N'Tablet Kalemi', 1900.00, 18, 1), (N'Monitör Kolu', 2200.00, 8, 1),
(N'Akýllý Priz', 450.00, 100, 1), (N'Wi-Fi Güçlendirici', 1100.00, 22, 1);

--> Outdoor & Kamp ürünleri <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Kamp Ocaðý', 850.00, 30, 2), (N'Uyku Tulumu -10C', 2100.00, 12, 2),
(N'2 Kiþilik Çadýr', 4500.00, 5, 2), (N'Kamp Sandalyesi', 750.00, 40, 2),
(N'Termos 1.2L', 1400.00, 15, 2), (N'Kafa Lambasý', 450.00, 60, 2),
(N'Kamp Baltasý', 950.00, 10, 2), (N'Hamak', 600.00, 25, 2),
(N'Su Geçirmez Sýrt Çantasý', 2800.00, 14, 2), (N'Portatif Masa', 1250.00, 9, 2),
(N'Yürüyüþ Batonu', 1100.00, 20, 2), (N'Kamp Mutfaðý Seti', 1800.00, 7, 2);

--> Mutfak Gereçleri ürünleri <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Filtre Kahve Makinesi', 3500.00, 8, 3), (N'Elektrikli Meyve Sýkacaðý', 1950.00, 14, 3),
(N'Airfryer XXL', 6200.00, 10, 3), (N'Döküm Izgara Tava', 1450.00, 20, 3),
(N'Býçak Seti 6lý', 2100.00, 15, 3), (N'Süt Köpürtücü', 350.00, 50, 3),
(N'Ekmek Kýzartma Makinesi', 1250.00, 18, 3), (N'Mutfak Tartýsý', 400.00, 45, 3),
(N'Çelik Kettle', 1600.00, 25, 3), (N'Blender Seti', 2850.00, 12, 3),
(N'Baharat Öðütücü', 550.00, 35, 3), (N'Waffle Makinesi', 1750.00, 6, 3);

--> Spor & Fitness <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Dumbbell Seti 20kg', 2800.00, 25, 4), (N'Yoga Matý 6mm', 550.00, 100, 4),
(N'Protein Tozu 2kg', 1450.00, 40, 4), (N'Direnç Lastiði Seti', 350.00, 80, 4),
(N'Aðýrlýk Sehpasý', 3200.00, 5, 4), (N'Barfiks Çubuðu', 750.00, 20, 4),
(N'Kettlebell 12kg', 1100.00, 15, 4), (N'Atlama Ýpi', 150.00, 150, 4),
(N'Pilates Topu', 450.00, 30, 4), (N'Boks Eldiveni', 1250.00, 12, 4),
(N'Shaker Karýþtýrýcý', 200.00, 200, 4), (N'Egzersiz Tekerleði', 300.00, 50, 4);

--> Kiþisel Bakým <--

INSERT INTO Products (ProductName, Price, Stock, CategoryID) VALUES 
(N'Sakal Þekillendirici', 1200.00, 18, 5), (N'Cilt Bakým Seti', 950.00, 22, 5),
(N'Elektrikli Diþ Fýrçasý', 2300.00, 30, 5), (N'Saç Kurutma Makinesi', 1850.00, 15, 5),
(N'Yüz Temizleme Cihazý', 1100.00, 25, 5), (N'Epilatör', 2600.00, 10, 5),
(N'Týraþ Makinesi Islak/Kuru', 3400.00, 12, 5), (N'Manikür Seti', 450.00, 40, 5),
(N'Saç Düzleþtirici', 1650.00, 20, 5), (N'Güneþ Kremi', 550.00, 80, 5),
(N'Parfüm 100ml', 4200.00, 14, 5), (N'Vücut Losyonu', 350.00, 60, 5);


--> 10 Adet Farklý Sipariþ Oluþturma <--

INSERT INTO Orders (CustomerID, OrderDate, TotalAmount) VALUES 
(1, '2026-02-10', 3700.00), -- Kadir Papaker
(2, '2026-02-11', 4500.00), -- Emre Papaker
(3, '2026-02-12', 1250.00), -- Emine Papaker
(4, '2026-02-13', 5200.00), -- Mustafa Papaker
(5, '2026-02-14', 15000.00),-- Cristiano Ronaldo
(6, '2026-02-15', 2300.00), -- Zeynep Bastýk
(1, '2026-02-16', 3100.00), -- Kadir (Tekrar geldi)
(5, '2026-02-17', 550.00),  -- Ronaldo (Ufak bir ekleme yaptý)
(2, '2026-02-18', 6200.00), -- Emre (Tekrar geldi)
(4, '2026-02-19', 2800.00); -- Mustafa (Tekrar geldi)
GO

--> Sipariþ Detaylarýný Girme (Sepet Ýçerikleri) <--

INSERT INTO OrderDetails (OrderID, ProductID, Quantity) VALUES 
(1, 1, 1), (1, 4, 1),   -- Kadir: Kulaklýk + Mouse
(2, 27, 1),              -- Emre: Airfryer XXL
(3, 38, 2),              -- Emine: Yoga Matý (2 adet)
(4, 2, 1),               -- Mustafa: Akýllý Saat
(5, 49, 1), (5, 55, 1),  -- Ronaldo: Sakal Þekillendirici + Parfüm
(6, 51, 1),              -- Zeynep: Elektrikli Diþ Fýrçasý
(7, 3, 1),               -- Kadir: SSD 1TB
(8, 44, 3),              -- Ronaldo: Atlama Ýpi (Antrenman için 3 tane)
(9, 27, 1),              -- Emre: Bir Airfryer daha (Hediye herhalde)
(10, 37, 1);             -- Mustafa: Dumbbell Seti
GO

--> [BÖLÜM 3: Sorgulama ve Analiz] <<--


--> Stok miktarý 20'den az olan ürünlerin adýný ve stok miktarýný, stok miktarýna göre "AZALAN" sýrada listeleme <--

SELECT ProductName, Stock
FROM Products
WHERE Stock < 20
ORDER BY Stock DESC;

--> Hangi müþteri, hangi tarihte sipariþ vermiþ? Sonuçta Müþteri Adý, Þehir, Sipariþ Tarihi ve Toplam Tutar gözüksün. <--

SELECT 
    C.FullName AS [Müþteri Adý], 
    C.City AS [Þehir], 
    O.OrderDate AS [Sipariþ Tarihi], 
    O.TotalAmount AS [Toplam Tutar]
FROM Customers C
INNER JOIN Orders O ON C.CustomerID = O.CustomerID
ORDER BY O.OrderDate DESC;

-->  "Kadir PAPAKER" isimli müþterinin aldýðý ürünlerin isimlerini, fiyatlarýný ve kategorilerini listeleme. <--

SELECT 
    C.FullName AS [Müþteri],
    P.ProductName AS [Ürün Adý],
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
    C.CategoryName AS [Kategori Adý], 
    COUNT(P.ProductID) AS [Ürün Sayýsý]
FROM Categories C
LEFT JOIN Products P ON C.CategoryID = P.CategoryID
GROUP BY C.CategoryName
ORDER BY [Ürün Sayýsý] DESC;

--> Her müþterinin þirkete kazandýrdýðý toplam ciro nedir? En çok harcama yapan müþteriden en aza doðru sýralama <--
  
SELECT 
    C.FullName AS [Müþteri Adý], 
    SUM(O.TotalAmount) AS [Toplam Ciro]
FROM Customers C
INNER JOIN Orders O ON C.CustomerID = O.CustomerID
GROUP BY C.FullName
ORDER BY [Toplam Ciro] DESC;  

--> Bugünün tarihine göre, sipariþlerin üzerinden kaç gün geçtiðini hesaplayan bir sorgu <--

SELECT 
    O.OrderID AS [Sipariþ No],
    C.FullName AS [Müþteri],
    O.OrderDate AS [Sipariþ Tarihi],
    GETDATE() AS [Bugünün Tarihi],
    DATEDIFF(DAY, O.OrderDate, GETDATE()) AS [Geçen Gün Sayýsý]
FROM Orders O
JOIN Customers C ON O.CustomerID = C.CustomerID
ORDER BY [Geçen Gün Sayýsý] DESC;

--> [BÖLÜM 4: Ýleri Seviye Veri Tabaný Nesneleri] <--

--> View (Görünüm) Oluþturma <--

CREATE VIEW vw_SiparisOzet AS
SELECT 
    C.FullName AS MusteriAdi,
    O.OrderDate AS SiparisTarihi,
    P.ProductName AS UrunAdi,
    OD.Quantity AS Adet,
    (OD.Quantity * P.Price) AS SatirToplami 
FROM Customers C
JOIN Orders O ON C.CustomerID = O.CustomerID
JOIN OrderDetails OD ON O.OrderID = OD.OrderID
JOIN Products P ON OD.ProductID = P.ProductID;
GO

--> View kontrolü tüm liste için

SELECT * FROM vw_SiparisOzet;

--> Sadece Kadir Papaker'in özetini görmek için

SELECT * FROM vw_SiparisOzet WHERE MusteriAdi = N'Kadir Papaker';


--> Yedekleme (Backup) <--

BACKUP DATABASE NovaStoreDB 
TO DISK = 'C:\Yedek\NovaStoreDB_Yedek.bak' 
WITH FORMAT, 
     STATS = 10;
GO
