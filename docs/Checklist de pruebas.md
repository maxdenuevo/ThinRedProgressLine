---
title: Checklist de pruebas — Thin Red Progress Line
tags:
  - thinredline
  - ios
  - testing
created: 2026-10-06
---

# Checklist de pruebas

Pasos para llevar ThinRedLine del simulador al reloj real y probarlo en el cine.

> [!info] Los 4 niveles de prueba en iOS (de más barato a más real)
> 1. **Unit tests** (`Cmd+U`): prueban lógica pura, como el cálculo de progreso o el merge de sesiones. Ya existen y pasan.
> 2. **Simulador**: un iPhone o reloj virtual en el Mac. Es rápido y no necesita firma, pero no muestra cómo se siente en la muñeca.
> 3. **Dispositivo real (cable/Wi‑Fi)**: Xcode instala la app en el iPhone y el reloj. Necesita firma.
> 4. **TestFlight**: la app se instala "de verdad" y no caduca. Necesita la cuenta de pago de Apple Developer (99 USD al año).

## 0. Antes de empezar

- [ ] Hacer el commit del rebuild (todo está en *staged*, sin commit)
- [ ] Confirmar que el iPhone tiene **iOS 26.2 o superior** y el reloj **watchOS 26.5 o superior**

> [!warning] Si las versiones son menores
> Hay que bajar el *deployment target* del proyecto. Si no, Xcode no deja instalar la app.

## 1. Simulador (unos 15 min)

Sirve para confirmar que la sincronización funciona antes de pelear con cables.

- [ ] Abrir `ThinRedLine.xcodeproj` en Xcode
- [ ] Elegir el scheme **ThinRedLineWatch Watch App** y como destino un reloj simulado emparejado (p. ej. Ultra 4 con iPhone 17)
- [ ] Run (`Cmd+R`). Se abren los dos simuladores
- [ ] En el iPhone simulado, buscar una película y empezarla
- [ ] La línea roja aparece en el reloj simulado

> [!note]
> Watch Connectivity entre simuladores a veces es lento o caprichoso. Si no sincroniza, no es grave: lo que vale es la prueba en hardware real.

## 2. Firma (una sola vez)

- [ ] Ir a Xcode → Settings → Accounts → **+** → Apple ID e iniciar sesión
- [ ] Abrir el target **ThinRedLine** → **Signing & Capabilities**, marcar "Automatically manage signing" y elegir el **Team**
- [ ] Repetir lo mismo con el target **ThinRedLineWatch Watch App**

> [!tip] Cuenta gratis vs. de pago
> Con la cuenta gratis las apps **caducan a los 7 días** (basta con volver a darle a Run) y no tienes TestFlight. Para probar está perfecto.

## 3. Conectar el iPhone

- [ ] Conectar el iPhone (**Max16**) al Mac por cable y aceptar "Confiar en este ordenador"
- [ ] En el iPhone, ir a Ajustes → Privacidad y seguridad → **Modo de desarrollador**, activarlo y reiniciar
- [ ] En Xcode, elegir el scheme **ThinRedLine** con destino **Max16** y darle a Run
- [ ] Si sale "Desarrollador no confiable", ir a Ajustes → General → VPN y gestión de dispositivos y confiar en el perfil

> [!note]
> El Modo de desarrollador solo aparece en Ajustes después de conectar el iPhone a Xcode.

## 4. Conectar el reloj

- [ ] Reloj emparejado con ese iPhone, desbloqueado, en el cargador y en la misma Wi‑Fi que el Mac
- [ ] En Xcode, abrir Window → **Devices and Simulators** y esperar a que aparezca el reloj
- [ ] En el reloj, ir a Ajustes → Privacidad y seguridad → **Modo de desarrollador**, activarlo y reiniciar
- [ ] Esperar a que termine "Preparing device…" (**10–30 min** la primera vez; no cancelar)
- [ ] Elegir el scheme **ThinRedLineWatch Watch App** con destino el Apple Watch y darle a Run

> [!tip] Ver los logs en vivo
> Abre **Console.app** en el Mac con los dispositivos conectados y filtra por `com.maxdenuevo.ThinRedLine`. Ahí ves qué envía y recibe cada lado.

## 5. Prueba en casa

- [ ] Al empezar la película en el iPhone, la línea aparece en el reloj
- [ ] Al levantar la muñeca, la línea sigue ahí, **sin vibración ni notificaciones**
- [ ] Con la app del iPhone cerrada del todo, el reloj sigue avanzando
- [ ] Al girar la Digital Crown, el cambio llega al iPhone
	- [ ] Anotar si la sensibilidad de la corona se siente bien (nunca se probó en hardware)
- [ ] Al ajustar o terminar la sesión en el iPhone, el reloj refleja el cambio
- [ ] En modo siempre activo (pantalla atenuada), la línea se lee y el track tenue desaparece
- [ ] Con el iPhone lejos o en modo avión, el reloj sigue funcionando solo
- [ ] La sesión termina sola unos 5 min después del final (para probarlo rápido, empezar con "empezó hace X minutos" cerca del final)

## 6. En el cine

- [ ] Seguir la checklist de `CinemaSetupView`:
	- [ ] Volver a la esfera del reloj (*Return to Clock*) configurado
	- [ ] Modo cine activado (tocar para despertar)
	- [ ] Abrir la app del reloj **antes** de que empiece la película
- [ ] Tomar notas:
	- [ ] ¿Molesta el brillo?
	- [ ] ¿La línea se lee de reojo?
	- [ ] ¿La sensibilidad de la corona funciona?
	- [ ] ¿Algo más?

### Notas del cine

- 

## 7. Después

- [ ] Ajustar la sensibilidad de la corona según lo observado
- [ ] Ícono de la app
- [ ] Caché offline (Core Data, pendiente)
- [ ] TestFlight (cuenta de pago), para usarla sin cable y sin caducidad de 7 días
