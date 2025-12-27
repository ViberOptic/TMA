; ===================================================================
; JUDUL: FLOOD EARLY WARNING SYSTEM DENGAN EXTERNAL MEMORY LOGGING
; MIKROKONTROLER: AT89S52 / AT89C51
; FREKUENSI CRYSTAL: 11.0592 MHz
; ===================================================================

; --- DEFINISI PIN ---
; LCD Pin (Mode 4-bit atau 8-bit disesuaikan dengan skematik)
RS      EQU P2.5
RW      EQU P2.6
EN      EQU P2.7
LCD_BUS EQU P0      ; LCD Data Bus (Disarankan P0 dengan Pull-up)

; ADC Control Pin
ADC_RD  EQU P3.7    ; Read Signal ke ADC
ADC_WR  EQU P3.6    ; Write Signal ke ADC (Start)
ADC_INTR EQU P3.5   ; Interrupt/Status dari ADC
ADC_DATA EQU P1     ; Input Data dari ADC

; Alarm Output
BUZZER  EQU P3.0
LED_RED EQU P3.1

; Batas Bahaya (Threshold)
BAHAYA_LEVEL EQU 200 ; Nilai 0-255 (Misal 200 = Tinggi)

    ORG 0000H
    SJMP START

; ===================================================================
; PROGRAM UTAMA
; ===================================================================
START:
    ; Inisialisasi Stack
    MOV SP, #30H
    
    ; Inisialisasi Port
    MOV P1, #0FFH   ; P1 sebagai Input (ADC)
    MOV P3, #0FFH   ; P3 sebagai Control/Input
    CLR BUZZER      ; Matikan Alarm
    CLR LED_RED
    
    ; Inisialisasi LCD
    ACALL LCD_INIT
    ACALL LCD_CLEAR
    
    ; Tulis Judul di Baris 1
    MOV A, #80H     ; Alamat baris 1
    ACALL LCD_CMD
    MOV DPTR, #MSG_TITLE
    ACALL LCD_PRINT_STR

    ; Inisialisasi Pointer Memori Eksternal untuk Logging
    ; Kita akan mulai menyimpan data dari alamat 0000H di SRAM eksternal
    MOV DPTR, #0000H 

MAIN_LOOP:
    ; 1. BACA DATA DARI ADC
    ACALL ADC_READ      ; Hasil ada di Akumulator A
    MOV R7, A           ; Simpan hasil pembacaan di R7 (Backup)

    ; 2. TAMPILKAN NILAI KE LCD (Baris 2)
    MOV A, #0C0H        ; Pindah kursor baris 2
    ACALL LCD_CMD
    
    MOV A, R7           ; Ambil nilai ADC
    ACALL CONVERT_TO_DEC ; Konversi Hex ke ASCII Decimal dan Tampil
    
    ; 3. CEK STATUS BAHAYA & KONTROL ALARM
    MOV A, R7
    CJNE A, #BAHAYA_LEVEL, CHECK_LOWER
    SJMP ALARM_ON       ; Jika sama persis
CHECK_LOWER:
    JC ALARM_OFF        ; Jika A < BAHAYA_LEVEL (Carry Set), Matikan Alarm
    ; Jika A > BAHAYA_LEVEL (Carry Clear), Lanjut ke Alarm ON

ALARM_ON:
    SETB BUZZER         ; Bunyikan Buzzer
    SETB LED_RED        ; Nyalakan LED
    MOV A, #'!'         ; Tampilkan tanda seru
    ACALL LCD_DAT
    SJMP LOGGING_DATA

ALARM_OFF:
    CLR BUZZER
    CLR LED_RED
    MOV A, #' '         ; Hapus tanda seru
    ACALL LCD_DAT

    ; 4. DATA LOGGING KE MEMORI EKSTERNAL
LOGGING_DATA:
    ; Memori eksternal (6264) diakses menggunakan MOVX
    ; DPTR sudah menunjuk ke alamat saat ini (mulai 0000H)
    
    MOV A, R7           ; Ambil data sensor
    MOVX @DPTR, A       ; Tulis data ke SRAM Eksternal
    
    INC DPTR            ; Naikkan alamat untuk data berikutnya
    
    ; Cek apakah memori penuh (Opsional, misal max 2000H)
    ; Di sini kita biarkan rolling over (FFFF -> 0000) atau loop sederhana
    
    ACALL DELAY_MS      ; Delay sampling rate
    SJMP MAIN_LOOP      ; Ulangi proses

; ===================================================================
; SUBROUTINE: ADC READ
; ===================================================================
ADC_READ:
    CLR ADC_WR          ; Kirim pulsa Low ke WR
    NOP
    SETB ADC_WR         ; WR High (Start Conversion triggered)
    
WAIT_ADC:
    JB ADC_INTR, WAIT_ADC ; Tunggu sampai INTR jadi Low (Selesai konversi)
    
    CLR ADC_RD          ; Aktifkan RD (Output Enable ADC)
    MOV A, ADC_DATA     ; Baca data dari Port 1
    SETB ADC_RD         ; Matikan RD
    RET

; ===================================================================
; SUBROUTINE: KONVERSI HEX KE DESIMAL & TAMPIL LCD
; Input: Akumulator A (00-FF)
; Output: Tampil 3 digit angka desimal di LCD
; ===================================================================
CONVERT_TO_DEC:
    MOV B, #100
    DIV AB              ; A = Ratusan, B = Sisa
    ADD A, #'0'         ; Ubah ke ASCII
    ACALL LCD_DAT       ; Tampilkan Ratusan
    
    MOV A, B            ; Ambil Sisa
    MOV B, #10
    DIV AB              ; A = Puluhan, B = Satuan
    ADD A, #'0'
    ACALL LCD_DAT       ; Tampilkan Puluhan
    
    MOV A, B            ; Ambil Satuan
    ADD A, #'0'
    ACALL LCD_DAT       ; Tampilkan Satuan
    RET

; ===================================================================
; DRIVER LCD (Sederhana)
; ===================================================================
LCD_INIT:
    MOV A, #38H     ; 2 lines, 5x7 matrix
    ACALL LCD_CMD
    ACALL DELAY_SHORT
    MOV A, #0EH     ; Display ON, Cursor ON
    ACALL LCD_CMD
    MOV A, #06H     ; Increment cursor
    ACALL LCD_CMD
    RET

LCD_CLEAR:
    MOV A, #01H
    ACALL LCD_CMD
    ACALL DELAY_SHORT
    RET

LCD_CMD:
    MOV LCD_BUS, A
    CLR RS
    CLR RW
    SETB EN
    ACALL DELAY_SHORT
    CLR EN
    RET

LCD_DAT:
    MOV LCD_BUS, A
    SETB RS
    CLR RW
    SETB EN
    ACALL DELAY_SHORT
    CLR EN
    RET

LCD_PRINT_STR:
    CLR A
    MOVC A, @A+DPTR
    JZ PRINT_EXIT
    ACALL LCD_DAT
    INC DPTR
    SJMP LCD_PRINT_STR
PRINT_EXIT:
    RET

; ===================================================================
; DELAY
; ===================================================================
DELAY_MS:           ; Delay cukup lama untuk sampling
    MOV R3, #20
DL1: MOV R4, #250
DL2: DJNZ R4, DL2
    DJNZ R3, DL1
    RET

DELAY_SHORT:        ; Delay pendek untuk LCD
    MOV R5, #100
    DJNZ R5, $
    RET

; ===================================================================
; DATA STRING
; ===================================================================
MSG_TITLE: DB "LEVEL AIR: ", 0

END