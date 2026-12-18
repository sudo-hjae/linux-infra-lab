-- db01 MariaDB 초기 구성 (infradb)
-- 실행: mysql -u root -p < init.sql
-- 실제 비밀번호는 저장소에 올리지 않음

CREATE DATABASE infradb;
USE infradb;

-- SHOW CREATE TABLE 결과 기준 (현재 서버와 동일)
CREATE TABLE `members` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `name` varchar(50) DEFAULT NULL,
  `role` varchar(50) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=latin1;
-- 개선점: 한글 저장을 위해서는 DEFAULT CHARSET=utf8mb4 로 만드는 것이 맞음

-- 동작 확인용 데이터 (Tomcat 연동 후 추가한 행)
INSERT INTO members (name, role) VALUES ('tomcat', 'WAS Server');

-- web01(192.168.56.10)에서만 접속 가능, 조회·추가 권한만 부여 (최소 권한)
CREATE USER 'webuser'@'192.168.56.10' IDENTIFIED BY '********';
GRANT SELECT, INSERT ON infradb.* TO 'webuser'@'192.168.56.10';
FLUSH PRIVILEGES;
