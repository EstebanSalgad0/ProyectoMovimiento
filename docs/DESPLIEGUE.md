# Despliegue en la nube — Cloudflare Pages

La app se publica gratis en **Cloudflare Pages**: <https://proyecto-movimiento.pages.dev>.

## Por qué alcanza con un hosting estático

| Parte | Dónde corre | ¿Necesita servidor? |
|-------|-------------|---------------------|
| App (Flutter web) | Archivos estáticos en Cloudflare | No |
| IA de movimiento (MediaPipe + motor en Dart) | Navegador de cada persona | No |
| Datos y cuentas | Navegador de cada persona (IndexedDB) | No |
| API Python (`servidor/`) | Solo local (Docker) | La app no la usa |

Cloudflare entrega HTTPS real, así que la cámara abre en cualquier celular sin avisos de certificado.

**Por qué Cloudflare Pages:** tráfico sin límite en el plan gratuito (la primera visita descarga unos
30–40 MB entre el modelo, MediaPipe y el motor gráfico), uso comercial permitido, servidores en Santiago y
vistas previas por cada *pull request*. Límite a vigilar: **25 MB por archivo** (hoy el mayor pesa 14 MB:
`pose/wasm/vision_wasm_internal.wasm`).

## Cómo se publica

Automático, desde GitHub Actions ([`.github/workflows/ci.yml`](../.github/workflows/ci.yml), job
`publicar`), **solo si pasan** las pruebas de la app y las de punta a punta:

| Evento | Resultado |
|--------|-----------|
| Push a `main` | Producción: <https://proyecto-movimiento.pages.dev> |
| *Pull request* | Vista previa: `https://<rama>.proyecto-movimiento.pages.dev` (aparece en el PR, en "Deployments") |

Se publica la misma compilación que se probó. Las cabeceras (caché del modelo y los recursos, permisos de
cámara) están en [`app/web/_headers`](../app/web/_headers), con las mismas reglas que el Caddyfile de Docker.

## Configuración (una sola vez)

1. **Cuenta:** crear una cuenta gratuita en <https://dash.cloudflare.com/sign-up>. No pide tarjeta.
2. **ID de la cuenta:** con la sesión iniciada, la dirección del navegador es
   `https://dash.cloudflare.com/<Account ID>/home`: el código de 32 caracteres es el **Account ID**.
3. **Token:** abrir <https://dash.cloudflare.com/profile/api-tokens> → **Create Token** → al final,
   *Create Custom Token* → **Get started**:
   - Nombre: `GitHub Actions - Proyecto Movimiento`
   - Permisos: **Account → Cloudflare Pages → Edit** y **Account → D1 → Edit** (base de la telemetría,
     ver [TRAZABILIDAD.md](TRAZABILIDAD.md))
   - Recursos de la cuenta: *Include → tu cuenta*
   - *Continue to summary* → *Create Token* → copiar el token (se muestra una sola vez).
4. **Secretos en GitHub** (desde la carpeta del proyecto; cada comando pide pegar el valor):

   ```bash
   gh secret set CLOUDFLARE_API_TOKEN
   gh secret set CLOUDFLARE_ACCOUNT_ID
   ```

   O en GitHub: *Settings → Secrets and variables → Actions → New repository secret*.

5. **Primera publicación:** cualquier push a `main` (por ejemplo, al fusionar un PR) publica la app; un PR
   abierto publica su vista previa con el siguiente push. El primer despliegue crea el proyecto `proyecto-movimiento` en Cloudflare. Si
   ese nombre ya está tomado por otra cuenta, Cloudflare agrega un sufijo a la dirección (se ve en el
   resumen del job y en *Workers & Pages*).

Sin los secretos, el job `publicar` se omite con un aviso y la CI sigue en verde.

### Publicar a mano (sin CI)

```bash
cd app && flutter build web --release --no-web-resources-cdn --no-wasm-dry-run && cd ..
npx wrangler login
npx wrangler pages deploy app/build/web --project-name=proyecto-movimiento --branch=main
```

## Estado, versiones y telemetría

Dónde revisar si la app está en línea, qué versión está publicada, las visitas y la telemetría anónima
(carga del modelo, rendimiento, errores, ejercicios): [TRAZABILIDAD.md](TRAZABILIDAD.md).

## Antes y durante la feria

- **Abrir la app una vez en cada equipo** que se lleve (celular, notebook) con buena conexión: el service
  worker guarda la app y el modelo, y después **funciona sin internet** (el wifi de las ferias suele fallar).
  En el celular, instalarla: Chrome → menú → *Instalar app*; Safari → Compartir → *Agregar a inicio*.
- **Código QR** con la dirección para que los visitantes la prueben en su teléfono.
- **Cuentas de demostración** (`maria.demo`, `carlos.demo`, `usuario.prueba`, clave `1234`): muestran
  historial, progreso y logros sin tener que crear cuenta. Se pueden restablecer en *Cuenta → Datos y
  privacidad*.
- **Encuadre:** apoyar el equipo a 2–3 m, con el cuerpo completo a la vista y buena luz de frente.
- Cada persona que pruebe en su teléfono guarda sus datos solo en su navegador: no se comparten ni se
  envían a ningún servidor.

## Problemas comunes

| Síntoma | Causa y solución |
|---------|------------------|
| El job `publicar` dice "Faltan los secretos" | Configurar el paso 4. |
| `Authentication error` en el job | El token no tiene el permiso *Cloudflare Pages → Edit* o el ID de la cuenta no corresponde. |
| Un archivo supera 25 MB | Cloudflare lo rechaza: comprimir o dividir el recurso (p. ej. animaciones nuevas). |
| La app muestra una versión vieja | El service worker se actualiza en la siguiente visita; recargar una vez más. |
