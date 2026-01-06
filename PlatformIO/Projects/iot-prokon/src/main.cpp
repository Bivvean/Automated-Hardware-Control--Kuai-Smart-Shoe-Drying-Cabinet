#include <Arduino.h>
#include <WiFi.h>
#include <Firebase_ESP_Client.h>
#include <Wire.h>
#include <LiquidCrystal_I2C.h>
#include <Keypad.h>

// Helper Firebase
#include "addons/TokenHelper.h"
#include "addons/RTDBHelper.h"

/* ======================= CONFIGURATION ========================== */
const char *ssids[] = {"Spryntomo", "Redmi Note 9 Pro", "WiFi Duffok"};
const char *passwords[] = {"adi321upi", "passwordnya", "19909604"};
const int wifiCount = 3;

#define API_KEY "AIzaSyBG7pMYc255KsHa0JQM3kVKGcKMHsDlPrQ"
#define DATABASE_URL "https://iot-esp32prokon-f6d17-default-rtdb.asia-southeast1.firebasedatabase.app/"

/* ================= HARDWARE OBJECTS =================== */
LiquidCrystal_I2C lcd(0x27, 20, 4);
FirebaseData fbdo;
FirebaseAuth auth;
FirebaseConfig config;

const byte ROWS = 4;
const byte COLS = 3;
char keys[ROWS][COLS] = {{'1', '2', '3'}, {'4', '5', '6'}, {'7', '8', '9'}, {'*', '0', '#'}};
byte rowPins[ROWS] = {14, 32, 33, 26};
byte colPins[COLS] = {27, 15, 25};
Keypad keypad = Keypad(makeKeymap(keys), rowPins, colPins, ROWS, COLS);

/* ================= SYSTEM VARIABLES ===================== */
const int FAN_COUNT = 7;
const int fanPins[FAN_COUNT] = {23, 19, 18, 5, 17, 16, 4};
bool fanStatus[FAN_COUNT] = {false};
unsigned long fanEndTime[FAN_COUNT] = {0};

enum MenuState
{
  MAIN_MENU,
  SET_TIMER_MENU,
  VALIDATION
};
MenuState currentState = MAIN_MENU;

int selectedFan = 0;
int pendingAction = 0;
String inputBuffer = "";
bool needsRefresh = true;
bool firebaseReady = false;
unsigned long lastFirebaseRead = 0;
const unsigned long firebaseInterval = 3000; // Cek Firebase setiap 3 detik

// Scrolling Variables
unsigned long lastScroll = 0;
int scrollPos = 0;
String scrollMsg = " Nyalakan Masing2 Fan & Set Timer | ";

/* ================= FUNCTION PROTOTYPES ================= */
void setFan(int i, bool on, int minutes, bool updateFirebase);
void handleFirebaseSync();
void connectToWiFi();
void setupFirebase();
void updateDisplay();
void handleMainMenu(char key);
void handleSubMenu(char key);
void handleValidation(char key);

/* ====================== SETUP ========================== */
void setup()
{
  Serial.begin(115200);
  Wire.begin(21, 22);
  lcd.init();
  lcd.backlight();

  for (int i = 0; i < FAN_COUNT; i++)
  {
    pinMode(fanPins[i], OUTPUT);
    digitalWrite(fanPins[i], LOW);
  }

  connectToWiFi();
  setupFirebase();
  lcd.clear();
}

/* ======================= LOOP ========================== */
void loop()
{
  char key = keypad.getKey();

  // 1. Logika Timer (Auto-Off)
  for (int i = 0; i < FAN_COUNT; i++)
  {
    if (fanStatus[i] && millis() >= fanEndTime[i])
    {
      setFan(i, false, 0, true); // Matikan dan update Firebase
      needsRefresh = true;
    }
  }

  // 2. Logika Firebase Sync (Aplikasi -> ESP32)
  if (firebaseReady && (millis() - lastFirebaseRead > firebaseInterval))
  {
    lastFirebaseRead = millis();
    handleFirebaseSync();
  }

  // 3. Logika Input Keypad
  if (key)
  {
    if (currentState == MAIN_MENU)
      handleMainMenu(key);
    else if (currentState == SET_TIMER_MENU)
      handleSubMenu(key);
    else if (currentState == VALIDATION)
      handleValidation(key);
    needsRefresh = true;
  }

  updateDisplay();
}

/* ================= CORE FAN CONTROL ===================== */
void setFan(int i, bool on, int minutes, bool updateFirebase)
{
  fanStatus[i] = on;
  digitalWrite(fanPins[i], on ? HIGH : LOW);

  if (on)
  {
    fanEndTime[i] = millis() + ((unsigned long)minutes * 60000UL);
  }
  else
  {
    fanEndTime[i] = 0;
  }

  // Kirim data ke Firebase agar aplikasi Flutter sinkron
  if (updateFirebase && Firebase.ready())
  {
    String path = "/dryer/fan" + String(i + 1);
    Firebase.RTDB.setBool(&fbdo, path + "/power", on);
    if (on)
      Firebase.RTDB.setInt(&fbdo, path + "/duration", minutes);
    else
      Firebase.RTDB.setInt(&fbdo, path + "/duration", 0);
  }
}

/* ================= FIREBASE LOGIC ===================== */
void handleFirebaseSync()
{
  for (int i = 0; i < FAN_COUNT; i++)
  {
    String path = "/dryer/fan" + String(i + 1);
    if (Firebase.RTDB.getBool(&fbdo, path + "/power"))
    {
      bool powerFromFB = fbdo.boolData();

      // Jika status di Firebase berbeda dengan status hardware
      if (powerFromFB != fanStatus[i])
      {
        int duration = 300; // Default
        if (powerFromFB && Firebase.RTDB.getInt(&fbdo, path + "/duration"))
        {
          duration = fbdo.intData();
        }
        // Update hardware tanpa kirim balik ke Firebase (cegah looping)
        setFan(i, powerFromFB, duration, false);
        needsRefresh = true;
      }
    }
  }
}

/* ================= KEYPAD HANDLERS ===================== */
void handleMainMenu(char key)
{
  if (key >= '1' && key <= '7')
  {
    selectedFan = key - '1';
    inputBuffer = "";
    currentState = SET_TIMER_MENU;
    lcd.clear();
  }
  else if (key == '8' || key == '9')
  {
    pendingAction = key - '0';
    currentState = VALIDATION;
    lcd.clear();
  }
}

void handleSubMenu(char key)
{
  if (key >= '0' && key <= '9')
  {
    if (inputBuffer.length() < 3)
      inputBuffer += key;
  }
  else if (key == '#')
  {
    int minutes = inputBuffer.toInt();

    if (minutes == 0)
    {
      // Jika user input 0, maka fan dimatikan
      setFan(selectedFan, false, 0, true);
    }
    else
    {
      // Jika input > 0, fan dinyalakan sesuai durasi
      setFan(selectedFan, true, minutes, true);
    }

    currentState = MAIN_MENU;
    lcd.clear();
  }
  else if (key == '*')
  {
    currentState = MAIN_MENU;
    lcd.clear();
  }
}

void handleValidation(char key)
{
  if (key == '#')
  {
    if (pendingAction == 8)
    { // NYALAKAN SEMUA
      for (int i = 0; i < FAN_COUNT; i++)
        setFan(i, true, 300, true);
    }
    else if (pendingAction == 9)
    { // MATIKAN SEMUA
      for (int i = 0; i < FAN_COUNT; i++)
        setFan(i, false, 0, true);
    }
    currentState = MAIN_MENU;
    lcd.clear();
  }
  else if (key == '*')
  {
    currentState = MAIN_MENU;
    lcd.clear();
  }
}

/* ================= UI & CONNECTION ===================== */
void updateDisplay()
{
  if (currentState == MAIN_MENU)
  {
    lcd.setCursor(0, 0);
    lcd.print("1-7:");
    if (millis() - lastScroll > 300)
    {
      lastScroll = millis();
      int displayWidth = 16;
      String part = scrollMsg.substring(scrollPos, scrollPos + displayWidth);
      if (part.length() < displayWidth)
        part += scrollMsg.substring(0, displayWidth - part.length());
      lcd.setCursor(4, 0);
      lcd.print(part);
      scrollPos = (scrollPos + 1) % scrollMsg.length();
    }

    if (needsRefresh)
    {
      lcd.setCursor(0, 1);
      lcd.print("8: NYALAKAN SEMUA   ");
      lcd.setCursor(0, 2);
      lcd.print("9: MATIKAN SEMUA    ");
      lcd.setCursor(0, 3);
      for (int i = 0; i < FAN_COUNT; i++)
      {
        lcd.print(i + 1);
        lcd.print(fanStatus[i] ? "*" : ".");
        lcd.print(" ");
      }
      lcd.print("(*=ON)");
      needsRefresh = false;
    }
  }
  else if (currentState == SET_TIMER_MENU)
  {
    lcd.setCursor(0, 0);
    lcd.print("PENGATURAN FAN ");
    lcd.print(selectedFan + 1);
    lcd.setCursor(0, 1);
    lcd.print("Durasi : ");
    lcd.print(inputBuffer);
    lcd.print(" Menit ");
    lcd.setCursor(0, 2);
    lcd.print("#: SIMPAN & NYALA");
    lcd.setCursor(0, 3);
    lcd.print("*: KEMBALI KE MENU  ");
  }
  else if (currentState == VALIDATION)
  {
    lcd.setCursor(0, 0);
    lcd.print("--- KONFIRMASI ---");
    lcd.setCursor(0, 1);
    lcd.print(pendingAction == 8 ? "Yakin Nyalakan Semua?" : "Yakin Matikan Semua?");
    lcd.setCursor(0, 2);
    lcd.print("#: Ya, Lanjutkan");
    lcd.setCursor(0, 3);
    lcd.print("*: Tidak, Batal");
  }
}

void connectToWiFi()
{
  for (int i = 0; i < wifiCount; i++)
  {
    lcd.clear();
    lcd.print("CONNECTING WIFI...");
    lcd.setCursor(0, 1);
    lcd.print(ssids[i]);
    WiFi.begin(ssids[i], passwords[i]);
    int attempts = 0;
    while (WiFi.status() != WL_CONNECTED && attempts < 15)
    {
      delay(500);
      attempts++;
    }
    if (WiFi.status() == WL_CONNECTED)
      return;
  }
  ESP.restart();
}

void setupFirebase()
{
  config.api_key = API_KEY;
  config.database_url = DATABASE_URL;
  if (Firebase.signUp(&config, &auth, "", ""))
  {
    firebaseReady = true;
    Firebase.begin(&config, &auth);
    Firebase.reconnectWiFi(true);
  }
}