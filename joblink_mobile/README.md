# JobLink Mobile

## Run on a physical Android device

The phone must be on the same Wi-Fi network as the computer running Docker.
Android cannot use `localhost` to reach the computer, so pass the computer's
current LAN IPv4 address when building or running the app:

```powershell
flutter run --dart-define=JOBLINK_API_HOST=192.168.1.14
```

Replace `192.168.1.14` with the computer's current Wi-Fi IPv4 address. For a
debug APK:

```powershell
flutter build apk --debug --dart-define=JOBLINK_API_HOST=192.168.1.14
```

The default Android development host is `192.168.1.14`. If the computer's
address changes, rebuild with the new address. The optional
`JOBLINK_API_BASE_URL` define can override the full API URL.

Start the backend from the repository root with `docker compose up -d backend`.
If the phone still cannot connect, allow inbound TCP port 3000 through the
computer's firewall and check that Docker publishes port 3000.

## Employer services

Employer accounts can open **Dịch vụ JobLink** from the profile tab to browse
system-configured packages and view orders, transactions, and entitlements.
Until a payment provider is configured, the app can create only a clearly
labelled pending order; it does not initiate a payment or unlock benefits.
