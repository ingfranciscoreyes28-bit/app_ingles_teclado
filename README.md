# KeylaClone (100% Gratis para uso personal en iOS)

Clon personal de **Keyla Pro** sin Mac y sin pagar licencia de Apple Developer:
- **Teclado nativo iOS (SwiftUI + UIKit):** QWERTY con `Ñ`, barra de traducción en vivo, desglose palabra por palabra al tocar, reemplazo de texto en 1 toque y traductor de portapapeles.
- **App principal iOS (SwiftUI):** Vocabulario guardado con pronunciación offline (`AVSpeechSynthesizer`), tarjetas de repaso tipo swipe, mini-quizzes por notificación local y ajustes sincronizados en Supabase (sin App Groups).
- **Backend liviano (Python + FastAPI):** Corre en tu servidor Ubuntu en Google Cloud, usa **Gemini Flash** (capa gratuita, y cambiable a Groq en 1 variable de entorno) + caché en **Supabase**.
- **Compilación gratuita en la nube:** GitHub Actions genera `KeylaClone-unsigned.ipa` con `CODE_SIGNING_ALLOWED=NO` para instalar desde Windows con **Sideloadly** o **SideStore**.

---

## Paso 1: Crear las tablas en Supabase (gratis)

1. Entra a tu proyecto en [Supabase](https://supabase.com) → **SQL Editor**.
2. Pega y ejecuta el contenido completo de `supabase/schema.sql`.
3. Ve a **Project Settings → API** y copia:
   - `Project URL` (`SUPABASE_URL`)
   - `service_role` secret key (`SUPABASE_SERVICE_KEY`)

---

## Paso 2: Levantar el backend en tu Ubuntu de Google Cloud

1. Obtén tu API key gratuita de Gemini en [Google AI Studio](https://aistudio.google.com/apikey).
2. En tu servidor Ubuntu:
   ```bash
   git clone <URL_DE_TU_REPO>
   cd app_ingles_teclado/backend
   python3 -m venv .venv
   source .venv/bin/activate
   pip install -r requirements.txt
   cp .env.example .env
   nano .env   # Completa GEMINI_API_KEY, SUPABASE_URL, SUPABASE_SERVICE_KEY y APP_API_TOKEN
   ```
3. Prueba que levante bien:
   ```bash
   uvicorn app.main:app --host 0.0.0.0 --port 8000
   ```
   Verifica desde tu navegador o terminal: `http://TU_IP:8000/health` (asegúrate de abrir el puerto `8000` en el firewall de Google Cloud VPC).
4. Para dejarlo corriendo 24/7 en segundo plano:
   ```bash
   sudo cp deploy/keyla-backend.service /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now keyla-backend
   sudo systemctl status keyla-backend
   ```

> **Tip opcional:** Si algún día quieres probar **Groq** para menor latencia, solo edita `.env` y pon `TRANSLATION_PROVIDER=groq` y tu `GROQ_API_KEY`.

---

## Paso 3: Compilar el `.ipa` sin firmar en GitHub Actions (sin Mac)

1. Sube este proyecto a un repositorio en GitHub.
2. Ve a **Settings → Secrets and variables → Actions** en tu repositorio y agrega estos 2 secrets:
   - `SERVER_BASE_URL` → ej. `http://34.xxx.xxx.xxx:8000` (o tu dominio `https://...`)
   - `APP_API_TOKEN` → el mismo token secreto que pusiste en `.env`
3. Ve a la pestaña **Actions → Build Unsigned iOS IPA → Run workflow**.
4. Cuando termine (~3 minutos), descarga el archivo **`KeylaClone-unsigned-ipa`**.

---

## Paso 4: Instalar en tu iPhone desde Windows (gratis)

1. Instala el `.ipa` descargado con **Sideloadly** o **SideStore** usando tu Apple ID gratuito.
   - *Nota:* SideStore (1) + KeylaClone (1) + KeylaKeyboard (1) usan los 3 App IDs gratuitos de Apple, por eso no incluimos Widget.
2. En tu iPhone, ve a **Ajustes → General → Gestión de VPN y dispositivos** y confía en tu perfil de Apple ID.
3. Activa el teclado:
   - **Ajustes → General → Teclado → Teclados → Agregar nuevo teclado → KeylaClone**.
   - Entra a **KeylaClone** en esa lista y activa **Permitir acceso completo** (necesario para conectarse a tu servidor Ubuntu).
4. **Evita el cartel molesto al traducir el portapapeles:**
   - Ve a **Ajustes → Apps → KeylaClone → Pegar desde otras apps → Permitir**.

¡Listo! Ya puedes abrir WhatsApp o cualquier app, tocar el globo del teclado para elegir **KeylaClone** y escribir en español viendo la traducción en vivo.
