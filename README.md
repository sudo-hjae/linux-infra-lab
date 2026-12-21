# linux-infra-lab

Rocky Linux 8 가상 서버 2대로 **웹 서버(web01: Apache + Tomcat)**와 **DB 서버(db01: MariaDB)**를 나눠 구축하고, 사용자가 접속하면 DB에 저장된 회원 목록을 웹 페이지로 보여 주는 **3-Tier 웹 서비스**를 직접 만든 프로젝트입니다.

컴퓨터공학특론(보안) 수업에서 Podman 실습을 하며 인프라 직무에 관심이 생겼고, 수업에서 스크립트가 자동으로 해 주던 환경 구성을 처음부터 직접 해 보고 싶어 시작했습니다.

명령어를 따라 치는 데 그치지 않고, 각 설정이 **왜 필요한지** 이해하며 진행하는 데 가장 신경 썼습니다.

## 구조도

```mermaid
flowchart LR
    U[사용자 브라우저]
    subgraph web01["web01 · 192.168.56.10 (방화벽: 80만 허용)"]
        A["Apache :80<br/>리버스 프록시"]
        T["Tomcat :8080<br/>JSP 실행"]
        C["Podman 컨테이너 :8082<br/>nginx"]
    end
    subgraph db01["db01 · 192.168.56.20"]
        D[("MariaDB :3306<br/>infradb.members")]
        B["백업 스크립트<br/>매일 03:00 cron"]
    end
    U -->|HTTP 80| A
    A -->|/infra/| T
    A -->|/myweb/| C
    T -->|JDBC 3306<br/>web01만 허용| D
    D -.-> B
```

- `/infra/members.jsp` 요청: 브라우저 → Apache(80) → Tomcat(8080) → MariaDB(3306)에서 조회 → Tomcat이 웹 페이지를 만들어 Apache를 거쳐 응답
- `/myweb/` 요청: 브라우저 → Apache(80) → Podman 컨테이너(서버 8082 → 컨테이너 안 nginx 80)
- 사용자는 Apache(80)에만 접근할 수 있고, Tomcat·컨테이너·DB는 외부에 직접 노출하지 않음

## 환경 및 사용 기술

| 구분 | 내용 |
| --- | --- |
| 가상화 | VirtualBox (VM 2대, 어댑터: NAT + 호스트 전용) |
| OS | Rocky Linux 8.10 |
| 웹 서버 | Apache httpd 2.4.37 (리버스 프록시) |
| WAS | Apache Tomcat 10.1.63, OpenJDK 17 (LTS) |
| DB | MariaDB 10.3.39, JDBC 드라이버 mariadb-java-client 4.0.0 |
| 컨테이너 | Podman 4.9.4 (rootless, systemd 사용자 서비스) |
| 보안 | firewalld, SELinux (Enforcing 유지) |
| 운영 | systemd, cron, chronyd |

| 서버 | IP (내부망) | 역할 |
| --- | --- | --- |
| web01 | 192.168.56.10 | Apache(80) → Tomcat(8080), Podman 컨테이너(8082) |
| db01 | 192.168.56.20 | MariaDB(3306, web01에서만 접속 허용), 매일 백업 |

## 구축 내용

| 단계 | 내용 | 관련 파일 |
| --- | --- | --- |
| 1. VM·네트워크 | VM 2대(web01, db01) 생성. 어댑터는 인터넷용 NAT + 내부망용 호스트 전용. 내부망에 DHCP가 없어 `nmcli`로 고정 IP 설정 | |
| 2. 접속·시간·방화벽 | 노트북에서 SSH로 원격 접속. 시간대를 Asia/Seoul로 맞추고 chronyd로 시간 동기화. firewalld는 http(80)만 허용 | |
| 3. 웹 서버 | Apache 설치, `systemctl enable --now`로 부팅 시 자동 시작, 테스트 페이지 확인 | |
| 4. DB 서버 | MariaDB 설치 후 `mysql_secure_installation`으로 초기 보안 설정. 웹용 계정(webuser)은 web01에서만 접속 가능하고 SELECT·INSERT 권한만 부여(최소 권한). 3306 포트는 rich rule로 web01만 허용 | [init.sql](db01/init.sql) |
| 5. WAS | OpenJDK 17 설치 후 Tomcat을 `/opt/tomcat`에 직접 설치. root가 아닌 전용 계정(tomcat)으로 실행하고, systemd 서비스 파일을 작성해 `systemctl`로 관리 | [tomcat.service](web01/tomcat/tomcat.service) |
| 6. 3-Tier 연결 | Apache 리버스 프록시로 `/infra` 요청을 Tomcat(8080)에 전달. Tomcat의 JSP가 JDBC로 db01에 접속해 회원 목록을 조회 | [tomcat-proxy.conf](web01/httpd/tomcat-proxy.conf), [members.jsp](web01/tomcat/members.jsp) |
| 7. 백업 자동화 | `mysqldump` 백업 스크립트를 cron으로 매일 03:00 실행. 7일 지난 백업은 자동 삭제, 백업 파일은 root만 읽을 수 있게(600) 설정. 표를 삭제한 뒤 백업으로 복구하는 테스트까지 진행 | [db_backup.sh](db01/db_backup.sh), [crontab.txt](db01/crontab.txt) |
| 8. 컨테이너 | Podman으로 nginx 컨테이너 실행, Containerfile로 직접 이미지 빌드, 볼륨 연결. Apache 리버스 프록시로 `/myweb/` 요청을 컨테이너에 전달하고, systemd 사용자 서비스로 등록해 재부팅 후 자동 시작 | [Containerfile](web01/podman/Containerfile), [container-proxy.conf](web01/httpd/container-proxy.conf) |

## 트러블슈팅

### 1. `/infra` 접속 시 503 Service Unavailable

- **증상**: Apache 리버스 프록시 설정 후 `/infra` 접속 시 503 에러. Tomcat은 `curl localhost:8080`으로 정상 응답
- **원인 분석**: `/var/log/httpd/error_log`에서 `Permission denied` 확인 → `getenforce` 결과 `Enforcing`. SELinux가 Apache(httpd)의 다른 포트 연결을 막고 있었음
- **해결**: SELinux를 끄지 않고 필요한 권한만 허용 → `setsebool -P httpd_can_network_connect 1`
- **배운 점**: 파일 권한(rwx)이 정상이어도 SELinux가 별도로 막을 수 있음. 에러가 나면 로그부터 확인

### 2. 컨테이너 볼륨 연결 후 403 Forbidden

- **증상**: `-v ~/vol-web:/usr/share/nginx/html`로 볼륨 연결 후 403 에러

  ![403](images/09-trouble-volume-403.png)
- **원인 분석**: `podman logs`에서 `Permission denied` 확인 → `ls -Z`로 보니 폴더 라벨이 `user_home_t`. 컨테이너 프로세스(`container_t`)는 사용자 홈 파일을 읽을 수 없도록 SELinux가 막고 있었음
- **해결**: 볼륨 옵션에 `:Z`를 붙여 라벨을 `container_file_t`로 변경 → 정상 동작
- **배운 점**: 같은 SELinux라도 503은 "네트워크 연결", 403은 "파일 접근"을 막은 것. 막은 대상에 맞게 필요한 것만 허용

### 3. JDBC 접속 시 SSL 에러

- **증상**: `members.jsp`에서 DB 접속 시 SSL 연결 시도 에러
- **원인 분석**: MariaDB JDBC 드라이버 4.0은 기본으로 TLS 접속을 시도하는데, 실습 DB에는 인증서가 없음
- **해결**: 실습 환경이라 접속 주소에 `?sslMode=disable` 추가
- **배운 점**: 실무에서는 TLS를 끄지 않고 DB에 인증서를 설정해 암호화 통신을 해야 함 (개선할 점 참고)

## 보안에서 신경 쓴 점

- **최소 권한**: 웹용 DB 계정은 web01에서만, SELECT·INSERT만 가능. Tomcat은 root가 아닌 전용 계정으로 실행
- **노출 최소화**: 외부에는 Apache(80)만 공개. Tomcat(8080), 컨테이너(8082)는 방화벽에 열지 않고 Apache를 통해서만 접근. DB(3306)는 web01에서만 허용
- **SELinux 유지**: 에러가 나도 SELinux를 끄지 않고 필요한 권한만 허용
- **비밀 정보 분리**: 백업 스크립트의 DB 비밀번호는 `/root/.my.cnf`(600)로 분리. 저장소에 올린 파일의 비밀번호는 모두 `********`로 가림

## 개선할 점

- JSP 안에 있는 DB 비밀번호를 Tomcat 설정(JNDI)이나 환경 변수로 분리
- DB에 TLS 인증서를 적용해 `sslMode=disable` 제거
- 표 문자 설정이 `latin1`이라 한글 저장 불가 → `utf8mb4`로 변경 필요
- 백업 파일을 같은 서버가 아닌 다른 곳에도 보관
- 손으로 한 설치 과정을 Ansible로 자동화
- `podman generate systemd`는 deprecated → Quadlet 방식으로 전환

## 폴더 구조

```
linux-infra-lab/
├── web01/
│   ├── httpd/      # Apache 리버스 프록시 설정 (Tomcat, 컨테이너)
│   ├── tomcat/     # systemd 서비스 파일, JSP
│   └── podman/     # Containerfile, 웹 페이지
├── db01/           # DB 초기 SQL, 백업 스크립트, cron, .my.cnf 예시
└── images/         # 단계별 스크린샷
```
