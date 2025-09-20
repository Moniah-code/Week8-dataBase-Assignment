-- ==============================================================
-- CAR BOOKING MANAGEMENT SYSTEM  (Full Version)
-- ==============================================================
DROP DATABASE IF EXISTS CarBookingDB;
CREATE DATABASE CarBookingDB CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE CarBookingDB;

-- -------------------------
-- 1. Lookup Tables
-- -------------------------
CREATE TABLE PaymentMethods (
    method_id   TINYINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    code        VARCHAR(20) NOT NULL UNIQUE,
    description VARCHAR(100)
) ENGINE=InnoDB;

INSERT INTO PaymentMethods (code, description)
VALUES ('mpesa','M-Pesa mobile payment'),
       ('card','Debit/Credit card'),
       ('cash','Cash payment');

CREATE TABLE BookingStatuses (
    status_id TINYINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    code      VARCHAR(20) NOT NULL UNIQUE,
    label     VARCHAR(50) NOT NULL
) ENGINE=InnoDB;

INSERT INTO BookingStatuses (code, label)
VALUES ('pending','Pending'),
       ('confirmed','Confirmed'),
       ('cancelled','Cancelled');

CREATE TABLE CarStatuses (
    status_id TINYINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    code      VARCHAR(20) NOT NULL UNIQUE,
    label     VARCHAR(50) NOT NULL
) ENGINE=InnoDB;

INSERT INTO CarStatuses (code, label)
VALUES ('available','Available'),
       ('booked','Booked'),
       ('maintenance','Maintenance');

-- -------------------------
-- 2. Core Entities
-- -------------------------
CREATE TABLE Customers (
    customer_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    full_name   VARCHAR(120) NOT NULL,
    email       VARCHAR(150) NOT NULL UNIQUE,
    phone       VARCHAR(30),
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE Branches (
    branch_id SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    name      VARCHAR(100) NOT NULL UNIQUE,
    address   VARCHAR(255),
    phone     VARCHAR(30)
) ENGINE=InnoDB;

CREATE TABLE Cars (
    car_id        INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    branch_id     SMALLINT UNSIGNED NOT NULL,
    license_plate VARCHAR(20) NOT NULL UNIQUE,
    make          VARCHAR(60) NOT NULL,
    model         VARCHAR(60) NOT NULL,
    year          YEAR NOT NULL,
    daily_rate    DECIMAL(10,2) NOT NULL,
    status_id     TINYINT UNSIGNED NOT NULL DEFAULT 1,
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (branch_id) REFERENCES Branches(branch_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (status_id) REFERENCES CarStatuses(status_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE TABLE CarRegistrationDetails (
    car_id       INT UNSIGNED PRIMARY KEY,
    vin          VARCHAR(50) NOT NULL UNIQUE,
    odometer_km  BIGINT UNSIGNED DEFAULT 0,
    insurance_expiry DATE,
    FOREIGN KEY (car_id) REFERENCES Cars(car_id)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- Many-to-Many features
CREATE TABLE CarFeatures (
    feature_id SMALLINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    code      VARCHAR(50) NOT NULL UNIQUE,
    description VARCHAR(150)
) ENGINE=InnoDB;

CREATE TABLE CarFeatureMap (
    car_id    INT UNSIGNED NOT NULL,
    feature_id SMALLINT UNSIGNED NOT NULL,
    PRIMARY KEY (car_id, feature_id),
    FOREIGN KEY (car_id) REFERENCES Cars(car_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    FOREIGN KEY (feature_id) REFERENCES CarFeatures(feature_id)
        ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB;

-- Bookings
CREATE TABLE Bookings (
    booking_id   BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    customer_id  INT UNSIGNED NOT NULL,
    car_id       INT UNSIGNED NOT NULL,
    start_date   DATE NOT NULL,
    end_date     DATE NOT NULL,
    total_price  DECIMAL(12,2) NOT NULL,
    status_id    TINYINT UNSIGNED NOT NULL DEFAULT 1,
    created_at   TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at   TIMESTAMP NULL ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (customer_id) REFERENCES Customers(customer_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (car_id) REFERENCES Cars(car_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    FOREIGN KEY (status_id) REFERENCES BookingStatuses(status_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CHECK (end_date >= start_date)
) ENGINE=InnoDB;

CREATE TABLE Payments (
    payment_id   BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    booking_id   BIGINT UNSIGNED NOT NULL,
    method_id    TINYINT UNSIGNED NOT NULL,
    amount       DECIMAL(12,2) NOT NULL,
    payment_date DATETIME DEFAULT CURRENT_TIMESTAMP,
    reference    VARCHAR(150),
    FOREIGN KEY (booking_id) REFERENCES Bookings(booking_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    FOREIGN KEY (method_id) REFERENCES PaymentMethods(method_id)
        ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB;

-- -------------------------
-- 3. TRIGGERS
-- -------------------------

-- When a booking is confirmed, set car status to 'booked'
DELIMITER //
CREATE TRIGGER trg_booking_confirmed
AFTER UPDATE ON Bookings
FOR EACH ROW
BEGIN
    IF NEW.status_id = (SELECT status_id FROM BookingStatuses WHERE code='confirmed')
       AND OLD.status_id <> NEW.status_id THEN
        UPDATE Cars
        SET status_id = (SELECT status_id FROM CarStatuses WHERE code='booked')
        WHERE car_id = NEW.car_id;
    END IF;
END;
//

-- When a booking is cancelled, set car status back to 'available'
CREATE TRIGGER trg_booking_cancelled
AFTER UPDATE ON Bookings
FOR EACH ROW
BEGIN
    IF NEW.status_id = (SELECT status_id FROM BookingStatuses WHERE code='cancelled')
       AND OLD.status_id <> NEW.status_id THEN
        UPDATE Cars
        SET status_id = (SELECT status_id FROM CarStatuses WHERE code='available')
        WHERE car_id = NEW.car_id;
    END IF;
END;
//
DELIMITER ;

-- -------------------------
-- 4. STORED PROCEDURE
-- -------------------------
DELIMITER //
CREATE PROCEDURE CreateBookingSafe(
    IN p_customer_id INT UNSIGNED,
    IN p_car_id      INT UNSIGNED,
    IN p_start DATE,
    IN p_end   DATE,
    IN p_total DECIMAL(12,2)
)
BEGIN
    DECLARE car_available BOOLEAN;

    -- Check if car has overlapping confirmed booking
    SELECT NOT EXISTS (
        SELECT 1 FROM Bookings b
        JOIN BookingStatuses s ON b.status_id = s.status_id
        WHERE b.car_id = p_car_id
          AND s.code = 'confirmed'
          AND p_start <= b.end_date
          AND p_end   >= b.start_date
    ) INTO car_available;

    IF car_available THEN
        INSERT INTO Bookings (customer_id, car_id, start_date, end_date, total_price, status_id)
        VALUES (p_customer_id, p_car_id, p_start, p_end, p_total,
                (SELECT status_id FROM BookingStatuses WHERE code='pending'));
    ELSE
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Car is already booked for the selected dates.';
    END IF;
END;
//
DELIMITER ;

-- -------------------------
-- 5. Sample Data
-- -------------------------
INSERT INTO Branches (name, address, phone)
VALUES ('Nairobi Central','Moi Ave','0700000001');

INSERT INTO Cars (branch_id, license_plate, make, model, year, daily_rate)
VALUES (1,'KAA-001A','Toyota','Corolla',2022,4000);

INSERT INTO Customers (full_name,email,phone)
VALUES ('Alice Wanjiru','alice@example.com','0712345678');

-- Example stored procedure call:
-- CALL CreateBookingSafe(1,1,'2025-09-25','2025-09-27',8000);
