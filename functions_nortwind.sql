SELECT * FROM products;
SELECT * FROM suppliers;

-- 1 ) Product id si girilen ürünün satışta olup olmadığını gösteren fonksiyon
--
-- Product tablosu kullanıldı çıktısı fonksiyonun text olarak ayarlanmıştır sebebi bir ürün bulunamadığında verilen mesajın görünebilmesidir.
-- Eğer hatalı bir giriş için verilen mesajı null olarak göstermek istersek return text yerine boolean olarak çevirip o şekilde kullanılabilir
--
-- fonksiyon içerisinde bir tanımlama yapıldı bu tanımlama için boolean kullanılma sebebi ürün için kontrol sağlanan discontinued kolonunun boolean olmasıdır.
--
-- Fonksiyon içerisinde basit sorgular harici bir tanımlama ve koşul işlemleri gerçekleştirildiği için dil olarak plpgsql seçilmiştir.
CREATE OR REPLACE FUNCTION nw_is_product_active(p_id int)
RETURNS  text
LANGUAGE plpgsql
AS $$
DECLARE
	product_situtation BOOLEAN;
BEGIN
	SELECT discontinued into product_situtation FROM products where product_id = p_id;

	IF NOT FOUND THEN
		RETURN 'Invalid Product Id';
	ELSE 
		RETURN product_situtation;
	END IF;
END

$$

SELECT * FROM  nw_is_product_active(5)  -- Beklenen çıktı 1 yani true olacak
SELECT * FROM  nw_is_product_active(74) -- Beklenen çıktı 0 false olacak 
SELECT * FROM  nw_is_product_active(97) -- Id geçersiz olduğundan çıktı invalid product id şeklinde olacaktır

-------------------------------------------------------------------------------------------------------------------------------------------
-- 2 ) Bir tedarikçinin kaç adet ürünü olduğunu gösteren fonksiyon
-- products tablosu kullandı. toplam ürün sayısı istendiği için RETURNS integer olarak ayarlandı
-- çıktı olarak her ne kadar olmaması gereksede her ihtimale karşı negatif durumlar için kontrol sağlandı.
-- case yapısı sql dilinin içerisinde yer aldığı için dil olarak sql seçildi.

CREATE OR REPLACE FUNCTION nw_supplier_product_amount(p_supplier_id int)
RETURNS int
LANGUAGE sql
AS $$
SELECT 
	CASE 
		WHEN SUM(units_in_stock) IS NULL THEN 0
		WHEN SUM(units_in_stock) < 0 THEN 0
		ELSE SUM(units_in_stock)
	END
FROM products
WHERE supplier_id = p_supplier_id;
$$

SELECT * FROM nw_supplier_product_amount(12) -- 12 id sine sahip supplier için 5 adet satır bekleniyor toplam 26+0+22+125+32
SELECT * FROM nw_supplier_product_amount(15) -- 15 id sine sahip supplier için 3 adet satır bekleniyor toplam 112+26+26
SELECT * FROM nw_supplier_product_amount(77) -- 77 id sine sahip supplier olmadığından sonuç 0 bekleniyor

------------------------------------------------------------------------------------------------------------------------------------------


-- 3 ) bir müşterinin belirli yıllardaki sipariş adedi
-- parametre olarak customer id ve siparişin adeti için sayılması gereken yıl girilmesi gerekmektedir.
-- Orders tablosu kullanıldı.order date kolununa göre sayılarak her bir customerin siparişleri sıralanıp sayılıyor.
-- customer id kullanıcı büyük harflerle oluşturulmuş bu sebeple parametre girildikten sonra kontrol edilirken kullanıcı ne girerse girsin büyük harfe çevrilip kontrol ediliyor.
-- tek bir basit sorgudan oluştuğundan dolayı LANGUAGE kısmı sql olarak seçildi.
CREATE OR REPLACE FUNCTION nw_customer_order_count(p_customer_id text, p_year int)
RETURNS int
LANGUAGE sql
AS $$
SELECT count(*) 
FROM orders 
where date_part('year',order_date)::int = p_year and UPPER(customer_id) = UPPER(p_customer_id)
$$

SELECT * FROM nw_customer_order_count('VINET',1996) -- beklenen çıktı bu customer için 1996 yılı için 3
SELECT * FROM nw_customer_order_count('blonp',1997) -- beklenen çıktı bu customer için 1997 yılı için 3 
SELECT * FROM nw_customer_order_count('asdwsf',1996) -- customer id rasgele verilmiştir sonuç 0 olacaktır.

----------------------------------------------------------------------------------------------------------------------------------------------------

-- 4 ) Müşterinin son sipariş tarihini veren fonksiyon
-- parametre olarak customer id kullanılarak herhangi bir müşterinin son sipariş tarihi döndürülür.
-- orders tablosu baz alınarak yapılan fonksiyonda tabloda karşılıksız order olmaması gerekiyor. ama her ihtimale karşı yanlış bir giriş için kontrol sağlanıyor ve dönüş yapılıyor.
-- içerisinde if gibi bir karmaşık koşullu bir kısım bulunduğundan ve tanımlama yapıldığından LANGUAGE olarak plpgsql seçildi.

CREATE OR REPLACE FUNCTION nw_customer_last_order_date(o_customer_id text)
RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
	last_order date;
BEGIN
	SELECT max(order_date) into last_order FROM orders where UPPER(customer_id) = UPPER(o_customer_id);

	IF last_order IS NULL THEN
		RETURN 'Kullanıcı id veya sipariş bulunamadı';
	ELSE 
		RETURN last_order;
	END IF;
END
$$

-- bu sorgu ile id kısmına göre son sipariş en üstte olacak şekilde görüntülenebilir
-- SELECT * FROM orders where customer_id = 'RATTC' order by order_date desc

SELECT * FROM nw_customer_last_order_date('asdce') -- rasgele yazılmış bir id için çıkış olmamalı hata mesajı beklenir
SELECT * FROM nw_customer_last_order_date('rattc') -- hanar için son sipariş çıktısı 1998-05-06 olmalı
SELECT * FROM nw_customer_last_order_date('LEHMS') -- hanar için son sipariş çıktısı 1998-05-05 olmalı


-----------------------------------------------------------------------------------------------------------------------------------------


-- 5 ) Bir siparişin indirim düşülmüş son halini hesaplayan fonksiyon
-- verilen order id için (birim fiyat x adet x indirim ) hesaplayarak toplam maliyeti hesaplayan fonksiyon.
-- sql çarpma işlemlerinde orjinal tipi koruduğundan otomatik olarak 2 virgüllü çıkış vermez cast işlemi ile sınırlandırdık tekrardan
-- tek bir basit sorgudan oluştuğundan dolayı LANGUAGE kısmı sql olarak seçildi.
CREATE OR REPLACE FUNCTION nw_order_gross_value(p_order_id int)
RETURNS numeric(12,2)
LANGUAGE sql
AS
$$
-- cast işlemi -> ::numeric(12,2)
SELECT sum((unit_price * quantity * (1- discount))::numeric(12,2)) FROM order_details where order_id = p_order_id
$$

SELECT * FROM nw_order_gross_value(10248)  -- 10248 order id için beklenen çıktı 14*12*1 + 9.8*10*1 + 34.8*5*1 
SELECT * FROM nw_order_gross_value(10263)  -- 10263 order id için beklenen çıktı 13.9*60*0.75 + 3.6*28*1 + 20.7*60*0.75 + 8*36*0.75 
SELECT * FROM nw_order_gross_value(10269)  -- 10269 order id için beklenen çıktı 2*60*0.95 + 27.8*20*0.95 
-- SELECT * FROM order_details where order_id = 10248



---------------------------------------------------------------------------------------------------------------------------------------

-- 6 ) belirli bir ürünün belirli tarihler arasındaki toplam geliri
-- orders ve order_details tabloları join işlemi ile birleştirilip product id order_details kısmından geri kalan tarih ve gelir kısımları order tablosundan çekildi
-- 3 parametreli bir fonksiyon ilk parametresi product id olarak belirlenir diğer 2 parametre istenen tarihlerin başlangıç ve bitişidir.
-- default değerler atandığından eğer 2. ve 3. parametre girilmezse hata vermez default değerler kullanılır.
-- karmaşık gibi dursada tek bir sorgu olduğundan dolayı LANGUAGE sql olarak seçildi.


CREATE OR REPLACE FUNCTION nw_product_revenue(p_product_id int, p_start date DEFAULT '1900-01-01', p_end date DEFAULT '9999-12-31')
RETURNS numeric(12,2)
LANGUAGE sql
AS
$$
SELECT COALESCE(SUM((unit_price * quantity * (1- discount))::numeric(12,2)),0.00)
FROM order_details o_d
INNER JOIN orders USING(order_id)
WHERE (orders.order_date > p_start AND orders.order_date < p_end) AND p_product_id = o_d.product_id
$$

SELECT * FROM nw_product_revenue(9,'1998-01-10','1999-10-01') -- bu tarihler arasında tek sipariş 97 * 3 çıktı 271 beklenir
SELECT * FROM nw_product_revenue(37,'1999-01-01','2010-01-01') -- bu tarihler arasında sipariş olmadığından 0 dönmesi beklenir
SELECT * FROM nw_product_revenue(43) --parametre olarak default değerler atandığından default tarihlere göre bir çıktı beklenir çıktı >= 0


-- yardımcı sorgular çıktılar için sağlama adına en az orderlılardan örnek alındı
-- SELECT * FROM orders;
-- SELECT count(*) total ,product_id FROM order_details group by product_id order by product_id
-- SELECT * FROM order_details inner join orders using(order_id) where product_id = 37



----------------------------------------------------------------------------------------------------------------------------------
-- 7 ) Ürün için önerilen sipariş miktarı: ürün stok miktarı ve order miktar toplamı reorder levelden düşükse ne kadar daha eklenmesi gerektiğini hesaplayan fonksiyon
-- basit bir tek parametreli fonksiyon verilen id ye göre stock ve order sayıları toplanıp reorder level ile karşılaştırılıyor sonuç negatifse ürün gerekiyor bu yüzden sayı veriyor
-- eğer değilse diğer durumlar için yeterli ürün olduğu varsayılıp 0 döndürüyor
-- koşul ifadesi ve tanımlama bulunduğu için plpgsql seçildi LANGUAGE olarak
CREATE OR REPLACE FUNCTION nw_reorder_suggestion(p_id int)
RETURNS int
LANGUAGE plpgsql
AS $$
DECLARE
	amount_diff INT;
BEGIN
	SELECT COALESCE((reorder_level - (units_in_stock + units_on_order)),0) into amount_diff FROM products where product_id = p_id;

	IF amount_diff > 0 THEN
		RETURN amount_diff;
	ELSE 
		RETURN 0;
	END IF;
END
$$


SELECT * FROM nw_reorder_suggestion(70) -- stock 15 + on_order 10 < reorder 30 çıktının 5 olması beklenir
SELECT * FROM nw_reorder_suggestion(54) -- stock 21 + on_order 0 > reorder 10 olduğundan çıktı 0 beklenir
SELECT * FROM nw_reorder_suggestion(2)  -- stock 17 + on_order 40 > reorder 25 olduğundan çıktı 0

--------------------------------------------------------------------------------------------------------------------

-- 8 ) belirli kategoride en çok gelir getiren ilk N tane ürünü listeleme fonksiyonu
-- fonksiyon çıktısına uygun tablo olması için gerekli kolonları aldık kolonları parametre olarak verilen id ye göre filtreleyip daha sonrasında gelirlerine göre azalan şekilde sıraladık.
-- limit default 5 olarak verildğinden 2. parametre koyulmazsa default 5 devreye girecektir
-- basit bir tek sorgu olduğundan language kısmı sql olarak seçilmiştir.
--  çıktımız tablo şeklinde birden fazla değer istediğinden returns tablo olarak belirlenmiştir

CREATE OR REPLACE FUNCTION nw_top_products_by_category(p_category_id int, p_limit int DEFAULT 5)
RETURNS TABLE(product_id int, product_name text, revenue numeric(12,2))
LANGUAGE sql
AS 
$$
SELECT 
product_id,
product_name,
(units_in_stock * unit_price)::numeric(12,2) as revenue
FROM products 
WHERE category_id = p_category_id 
ORDER BY revenue DESC
LIMIT p_limit;
$$

select * from nw_top_products_by_category(2) -- limit değeri girilmediğinden default 5 olarak ilk 5 listelenir
select * from nw_top_products_by_category(7,3) -- 7 category id sine sahip en çok kar getiren 3 product listelenir 
select * from nw_top_products_by_category(24) -- geçersiz category id olduğundan boş bir tablo beklenir

-------------------------------------------------------------------------------------------------------------------------------------------------

-- 9 ) bir personelin yaptığı satışların toplam tutarı tarih aralığı belirtilebilecek bir fonksiyon
-- bir elemanın belirli tarihler arası yaptığı tüm satışların toplamı için kullanılan fonksiyon
-- orders ve orderdetails tablolar joinlenerek orders tablosundan employee id kullanmıştır geri kalan bilgiler details tablosundan hesaplanıyor.
-- tek bir sorgu için sql language kullanılmıştır

CREATE OR REPLACE FUNCTION nw_employee_sales_total(e_id int, o_start date DEFAULT '1900-01-01', o_end date DEFAULT '9999-12-31')
RETURNS numeric
LANGUAGE sql
AS
$$
SELECT 
COALESCE(SUM((unit_price * quantity * (1- discount))::numeric(12,2)),0.00) total
FROM orders o
INNER JOIN order_details od ON o.order_id = od.order_id
WHERE (o.order_date > o_start  AND o.order_date < o_end ) AND o.employee_id = e_id
$$


select * from nw_employee_sales_total(2) -- default tarihleri kullanarak bütün satışları sayar sonuç yaklaşık 166537 olarak çıkar
select * from nw_employee_sales_total(15) -- bu id ye sahip çalışan olmadığından sonuç 0 gelecek
select * from nw_employee_sales_total(5,'1996-07-10','1996-07-12') -- bu tarihler spesifik olarak 1 satışlık aralığı içerir sonuç yaklaşık 556 beklenir


-------------------------------------------------------------------------------------------------------------------------------------------------------


--  10 ) belirtilen bir kargo firmasının seçilen yıldai siparişlerini listeler
-- İstediğimiz çıktı tablo şeklinde olmalıydı bu yüzden returns table kullanıldı kolon_ismi veri tipi şeklinde
-- default bir değer verilmediği için 2 parametrede girilmek zorunda.
-- basit bir sorgu olduğundan tek sorgu için hep kullandığımız gibi language sql olarak kullanıldı
CREATE OR REPLACE FUNCTION nw_orders_by_shipper(s_id int, c_year int)
RETURNS TABLE(order_id int, order_date date, customer_id text, freight numeric(12,2))
LANGUAGE sql
AS 
$$
SELECT
order_id,
order_date,
customer_id,
freight
FROM orders
WHERE date_part('year',order_date)::int = c_year AND orders.ship_via = s_id
$$


select * from nw_orders_by_shipper(2,1998) -- beklenen çıktı >= 1
select * from nw_orders_by_shipper(3,1997) -- beklenen çıktı >= 1
select * from nw_orders_by_shipper(6,1997) -- herhangi bir orderda kullanılmadığından boş tablo bekleniyor




