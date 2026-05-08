USE RikkeiClinicDB;
/*
Phân tích kỹ thuật (Anti Double-booking):
1. Số lượng & Thời điểm: Cần 2 Trigger (BEFORE INSERT và BEFORE UPDATE). Dùng BEFORE để check và chặn trước khi dữ liệu được ghi vào DB.
2. Xử lý Ngoại lệ 1 (Lịch đã hủy): Thêm điều kiện `status != 'Cancelled'` vào câu Query kiểm tra trùng lặp.
3. Xử lý Ngoại lệ 2 (Tự trùng chính mình khi Update): Trong Trigger Update,
 thêm điều kiện `appointment_id != NEW.appointment_id` để máy hiểu là "bỏ qua tao ra, đi check mấy thằng khác thôi".
*/

-- 1. TRIGGER CHO THAO TÁC THÊM MỚI

DELIMITER //
CREATE TRIGGER PreventDoubleBooking_Insert
BEFORE INSERT ON Appointments
FOR EACH ROW
BEGIN
    -- Check xem có ca nào khác cùng bác sĩ, cùng giờ mà CHƯA HỦY không
    IF EXISTS (
        SELECT 1 FROM Appointments 
        WHERE doctor_id = NEW.doctor_id 
          AND appointment_date = NEW.appointment_date 
          AND status != 'Cancelled'
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi: Bác sĩ đã có lịch hẹn vào khung giờ này';
    END IF;
END //
DELIMITER ;

-- TRIGGER CHO THAO TÁC CẬP NHẬT (UPDATE)

DELIMITER //
CREATE TRIGGER PreventDoubleBooking_Update
BEFORE UPDATE ON Appointments
FOR EACH ROW
BEGIN
    -- Thêm điều kiện appointment_id != NEW.appointment_id để fix Ngoại lệ 2
    IF EXISTS (
        SELECT 1 FROM Appointments 
        WHERE doctor_id = NEW.doctor_id 
          AND appointment_date = NEW.appointment_date 
          AND status != 'Cancelled'
          AND appointment_id != NEW.appointment_id 
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi: Bác sĩ đã có lịch hẹn vào khung giờ này';
    END IF;
END //
DELIMITER ;

-- 3. KỊCH BẢN KIỂM THỬ (
-- Lịch gốc đang có (Từ dữ liệu cũ): ID 104, Bác sĩ 101, '2026-06-10 08:30:00', 'Pending'

-- Kịch bản 1: Lịch mới vào khung giờ trống -> Thành công
INSERT INTO Appointments(appointment_id, patient_id, doctor_id, appointment_date, status) 
VALUES (201, 2, 101, '2026-06-10 10:00:00', 'Pending');

-- Kịch bản 2: Lịch mới chen vào giờ đang Pending của bác sĩ 101 -> Bị chặn & Báo lỗi
INSERT INTO Appointments(appointment_id, patient_id, doctor_id, appointment_date, status) 
VALUES (202, 3, 101, '2026-06-10 08:30:00', 'Pending');

-- Kịch bản 3: Hủy ca 104, sau đó xếp người khác vào -> Thành công 
UPDATE Appointments SET status = 'Cancelled' WHERE appointment_id = 104;
INSERT INTO Appointments(appointment_id, patient_id, doctor_id, appointment_date, status) 
VALUES (203, 3, 101, '2026-06-10 08:30:00', 'Pending');

-- Kịch bản 4: Đổi trạng thái lịch 201 từ Pending sang Completed -> Thành công 
UPDATE Appointments SET status = 'Completed' WHERE appointment_id = 201;