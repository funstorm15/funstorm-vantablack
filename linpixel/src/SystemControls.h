#pragma once
#include <QObject>
#include <QTimer>
#include <QVariantList>

// Quick settings that replace the tray: Wi-Fi, Bluetooth, brightness, power profile,
// night light, do not disturb, keep awake, battery details and session actions.
// Everything refreshes only while `active` (the Controls tab is visible): zero idle cost.
class SystemControls : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)

    Q_PROPERTY(bool wifiAvailable READ wifiAvailable NOTIFY networkChanged)
    Q_PROPERTY(bool wifiEnabled READ wifiEnabled NOTIFY networkChanged)
    Q_PROPERTY(QString wifiSsid READ wifiSsid NOTIFY networkChanged)
    Q_PROPERTY(int wifiSignal READ wifiSignal NOTIFY networkChanged)
    Q_PROPERTY(QString wiredName READ wiredName NOTIFY networkChanged)
    Q_PROPERTY(QVariantList networks READ networks NOTIFY networkChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY networkChanged)

    Q_PROPERTY(bool btAvailable READ btAvailable NOTIFY bluetoothChanged)
    Q_PROPERTY(bool btPowered READ btPowered NOTIFY bluetoothChanged)
    Q_PROPERTY(int btConnectedCount READ btConnectedCount NOTIFY bluetoothChanged)
    Q_PROPERTY(QVariantList btDevices READ btDevices NOTIFY bluetoothChanged)

    Q_PROPERTY(bool brightnessAvailable READ brightnessAvailable NOTIFY brightnessChanged)
    Q_PROPERTY(int brightness READ brightness NOTIFY brightnessChanged)

    Q_PROPERTY(QString powerProfile READ powerProfile NOTIFY powerChanged)
    Q_PROPERTY(QStringList powerProfiles READ powerProfiles NOTIFY powerChanged)
    Q_PROPERTY(QString batteryTime READ batteryTime NOTIFY powerChanged)

    Q_PROPERTY(bool nightLightAvailable READ nightLightAvailable NOTIFY nightLightChanged)
    Q_PROPERTY(bool nightLightOn READ nightLightOn NOTIFY nightLightChanged)
    Q_PROPERTY(bool doNotDisturb READ doNotDisturb NOTIFY dndChanged)
    Q_PROPERTY(bool keepAwake READ keepAwake NOTIFY keepAwakeChanged)

public:
    explicit SystemControls(QObject *parent = nullptr);
    ~SystemControls() override;

    bool active() const { return m_active; }
    void setActive(bool a);

    bool wifiAvailable() const { return m_wifiAvailable; }
    bool wifiEnabled() const { return m_wifiEnabled; }
    QString wifiSsid() const { return m_wifiSsid; }
    int wifiSignal() const { return m_wifiSignal; }
    QString wiredName() const { return m_wired; }
    QVariantList networks() const { return m_networks; }
    bool scanning() const { return m_scanning; }

    bool btAvailable() const { return m_btAvailable; }
    bool btPowered() const { return m_btPowered; }
    int btConnectedCount() const { return m_btConnectedCount; }
    QVariantList btDevices() const { return m_btDevices; }

    bool brightnessAvailable() const { return !m_display.isEmpty() && m_maxBrightness > 0; }
    int brightness() const;

    QString powerProfile() const { return m_profile; }
    QStringList powerProfiles() const { return m_profiles; }
    QString batteryTime() const { return m_batteryTime; }

    bool nightLightAvailable() const { return m_nightAvailable; }
    bool nightLightOn() const { return m_nightRunning; }
    bool doNotDisturb() const { return m_dndCookie != 0; }
    bool keepAwake() const { return m_awakeCookie != 0; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void setWifiEnabled(bool on);
    Q_INVOKABLE void scanWifi();
    Q_INVOKABLE void connectWifi(const QString &ssid);
    Q_INVOKABLE void disconnectWifi();
    Q_INVOKABLE void setBtPowered(bool on);
    Q_INVOKABLE void toggleBtDevice(const QString &mac, bool connected);
    Q_INVOKABLE void setBrightness(int percent);
    Q_INVOKABLE void setPowerProfile(const QString &profile);
    Q_INVOKABLE void toggleNightLight();
    Q_INVOKABLE void setDoNotDisturb(bool on);
    Q_INVOKABLE void setKeepAwake(bool on);
    Q_INVOKABLE void sessionAction(const QString &action); // lock | sleep | logout | restart | shutdown
    Q_INVOKABLE void openSettings(const QString &module);  // systemsettings module

signals:
    void activeChanged();
    void networkChanged();
    void bluetoothChanged();
    void brightnessChanged();
    void powerChanged();
    void nightLightChanged();
    void dndChanged();
    void keepAwakeChanged();

private slots:
    void onDbusNetworkEvent();
    void onDbusBluetoothEvent();

private:
    void refreshNetwork();
    void refreshBluetooth();
    void refreshBrightness();
    void refreshPower();
    void refreshNightLight();
    void restoreNightLight();
    void run(const QString &program, const QStringList &args, std::function<void(const QString &)> done = {});

    bool m_active = false;
    QTimer m_poll;
    QTimer m_netDebounce;
    QTimer m_btDebounce;
    bool m_wifiAvailable = false, m_wifiEnabled = false, m_scanning = false;
    QString m_wifiSsid, m_wired;
    int m_wifiSignal = 0;
    QVariantList m_networks;
    bool m_btAvailable = false, m_btPowered = false;
    int m_btConnectedCount = 0;
    QVariantList m_btDevices;
    QString m_display;
    int m_rawBrightness = 0, m_maxBrightness = 0;
    qint64 m_lastBrightnessSet = 0;
    QString m_profile, m_batteryTime;
    QStringList m_profiles;
    bool m_nightAvailable = false, m_nightRunning = false;
    uint m_nightCookie = 0, m_dndCookie = 0, m_awakeCookie = 0;
};
