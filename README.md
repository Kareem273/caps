# Yalla Match — Sports Booking Platform

Clean Modular Monolith architecture separated into independent **Backend** (.NET 10) and **Frontend** (Admin Dashboard + Flutter Mobile App) modules.

## Project Structure

```text
caps/
  run-all.ps1                    # One-command dev launcher (Backend API + Admin Dashboard)
  backend/
    YallaMatch.sln               # .NET 10 solution
    database/                    # SQL Server schema & ERD documentation
    src/
      YallaMatch.Domain/         # Core domain entities, enums, venue RBAC matrix, legacy isolation
      YallaMatch.Contracts/      # Request & response contracts
      YallaMatch.Application/    # Service abstractions & DTO mappers
      YallaMatch.Infrastructure/ # EF Core DbContext, Migrations, Slot Locking, SignalR Hub, Security
      YallaMatch.Api/            # REST Controllers, DI composition root, runtime configuration
    tests/
      YallaMatch.Api.Tests/      # Concurrency, RBAC, SignalR, & architecture boundary tests
  frontend/
    admin/                       # Sports-Dashboard (React + Vite + Tailwind)
    mobile/                      # Yalla Match Flutter App (feature-first layout under lib/)
  docs/                          # System documentation
  presentation/                  # Presentation deck
```

## Quick Start

1. Run everything locally (auto-detects SQL Server or falls back to SQLite `http-sqlite` profile):

```powershell
.\run-all.ps1
```

2. Run backend integration & concurrency tests:

```powershell
dotnet run --project backend/tests/YallaMatch.Api.Tests/YallaMatch.Api.Tests.csproj
```

3. Run Flutter mobile app:

```powershell
cd frontend/mobile
flutter pub get
flutter run
```
