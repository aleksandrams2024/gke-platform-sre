# Guía paso a paso (versión gratis, sin tarjeta)

Todo funciona dentro del navegador, con tu cuenta de GitHub. No hay que instalar nada en tu PC ni meter ninguna tarjeta.

**Qué vas a montar:** un cluster de Kubernetes de verdad (con *kind*) dentro de un GitHub Codespace, una app desplegada con Helm en dos entornos (dev y prod), Prometheus y Grafana con alertas, entornos que se borran solos y un pipeline de GitHub Actions que prueba todo en cada cambio.

**Lo que es gratis y sus límites (cuenta personal de GitHub):**
- Codespaces: unas 60 horas al mes con la máquina de 2 núcleos. Para no gastarlas, apaga el Codespace al terminar (paso 12). Si no lo usas, se apaga solo a los 30 minutos.
- GitHub Actions: gratis en repositorios públicos.
- ghcr.io (registro de imágenes de GitHub): gratis.

> Cómo leer esta guía: lo que está en un recuadro gris es un comando. Cópialo, pégalo en la **terminal** del Codespace (clic derecho > Pegar, o Ctrl+Shift+V) y pulsa Enter. Espera a que termine antes de pegar el siguiente.

---

## Paso 1. Sube los archivos a tu repositorio

Ya tienes creado el repositorio público vacío `aleksandrams2024/gke-platform-sre`.

1. En tu PC, haz clic derecho sobre `gke-platform-sre-codespaces.zip` y elige **Extraer todo**. Esto ya viene con Windows, no hay que instalar nada. Se crea una carpeta; dentro hay otra carpeta llamada `gke-platform-sre`. Entra en ella.
2. Abre https://github.com/aleksandrams2024/gke-platform-sre en el navegador.
3. Pulsa el enlace **uploading an existing file**.
4. En la carpeta `gke-platform-sre`, selecciona **todo** su contenido con Ctrl+A. Tienen que verse carpetas como `.devcontainer`, `.github`, `app`, `helm`... Arrástralo a la página de GitHub.
5. Espera a que suban todos los archivos. Abajo, en "Commit changes", pulsa el botón verde **Commit changes**.
6. Comprueba que en el repositorio aparecen las carpetas `.devcontainer` y `.github`. Si faltan, vuelve a arrastrar solo esas dos carpetas.

Nada más subir los archivos, GitHub ejecuta el pipeline automáticamente. Lo veremos en el paso 7.

## Paso 2. Abre tu Codespace (tu ordenador en la nube)

1. En la página del repositorio, pulsa el botón verde **Code**, abre la pestaña **Codespaces** y pulsa **Create codespace on main**.
2. Se abre un editor (VS Code) en el navegador. La primera vez tarda **5-10 minutos** en preparar las herramientas. Abajo verás una terminal con texto avanzando.
3. Cuando termine, la terminal mostrará `Listo. Siguiente paso: ./scripts/up.sh`.

Si no ves ninguna terminal, ábrela desde el menú (las tres rayas arriba a la izquierda) > **Terminal** > **New Terminal**.

Comprueba que todo está instalado:

```
kind version && kubectl version --client && helm version --short
```

## Paso 3. Crea toda la plataforma con un solo comando

```
./scripts/up.sh
```

Tarda **8-12 minutos**. Hace 6 cosas, y las verás numeradas en azul:
1. Crea un cluster de Kubernetes (kind) dentro del Codespace.
2. Construye la imagen Docker de la app y la carga en el cluster.
3. Instala Prometheus, Grafana y Alertmanager. Es lo que más tarda.
4. Despliega la app en el entorno **demo-dev**.
5. Despliega la app en el entorno **demo-prod**, con 2 réplicas.
6. Hace una prueba automática: tienen que salir tres líneas `OK`.

Al final verás un recuadro **TODO LISTO** con la contraseña de Grafana. Cópiala en algún sitio.

Si algo falla a medias, vuelve a ejecutar `./scripts/up.sh`. Se puede repetir sin problemas y continúa donde se quedó.

## Paso 4. Mira lo que hay en el cluster

```
kubectl get pods -A
```

Todos los pods deberían estar en `Running`. Los namespaces que importan son `monitoring` (Prometheus y Grafana), `demo-dev` y `demo-prod`.

## Paso 5. Prueba la app

```
./scripts/open.sh app
```

Abajo a la derecha aparece un aviso con el botón **Open in Browser**. Púlsalo. Si no aparece, ve a la pestaña **PORTS** de abajo y pulsa el icono del globo del puerto 8080.

Añade al final de la dirección del navegador:
- `/` : información de la app.
- `/healthz` : la app está viva.
- `/secret-check` : la app puede leer su secreto. Debe decir `"secret_readable": true`. Nunca muestra el secreto, solo su longitud.
- `/metrics` : las métricas que lee Prometheus.

Para cerrar el túnel, vuelve a la terminal y pulsa **Ctrl+C**.

## Paso 6. Grafana y las alertas

```
./scripts/open.sh grafana
```

Pulsa **Open in Browser**. Usuario: `admin`. La contraseña es la del paso 3.

Si la perdiste, ejecuta este comando en otra terminal (pulsa el **+** de la terminal):

```
kubectl -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

En Grafana ve a **Dashboards** y abre **demo-app (RED)**: peticiones por segundo, porcentaje de errores, latencia y reinicios.

Para ver las reglas de alerta, cierra Grafana con Ctrl+C y ejecuta:

```
./scripts/open.sh prometheus
```

Abre la sección **Alerts**. Ahí están `DemoAppHighErrorRate` y `DemoAppPodRestarting`.

## Paso 7. El pipeline de GitHub Actions

En tu repositorio, abre la pestaña **Actions** y entra en la ejecución **ci**. Tiene 3 trabajos:
1. **validate**: comprueba el código Terraform de GCP (`fmt` y `validate`, sin crear nada en la nube), el chart de Helm, los scripts y el código Python.
2. **test-in-kind**: crea un cluster kind dentro del servidor de GitHub, despliega dev y prod, ejecuta las pruebas, comprueba que los endpoints de caos están desactivados en prod y prueba el ciclo completo de un entorno temporal.
3. **publish**: publica la imagen en `ghcr.io/aleksandrams2024/demo-app`. Solo se ejecuta en `main`. La verás en tu perfil de GitHub > **Packages**.

Si sale en rojo, entra en el paso que falla y lee las últimas líneas. Si no lo entiendes, copia ese texto y pásamelo.

## Paso 8. Entornos de autoservicio que se borran solos

Crea un entorno llamado `prueba1` que caduca en 1 hora:

```
./scripts/new_env.sh prueba1 1 ale
kubectl get namespaces -l managed-by=new-env
```

Mira qué borraría la limpieza. Por defecto solo lo enseña, no borra nada:

```
./scripts/cleanup_envs.py
```

Para no esperar una hora, simula que ya caducó y lanza la limpieza de verdad:

```
kubectl annotate namespace demo-prueba1 expires-at=2000-01-01T00:00:00Z --overwrite
./scripts/cleanup_envs.py --apply
```

## Paso 9. Comprueba la seguridad de red (NetworkPolicy)

La app solo acepta tráfico de su propio namespace y de Prometheus. Desde otro namespace, la conexión debe quedarse bloqueada:

```
kubectl run prueba-red -n default --rm -i --restart=Never --image=curlimages/curl -- curl -s -m 5 http://demo-app.demo-dev
```

Tiene que fallar por tiempo agotado, con algo como `exit code 28`. Desde dentro de demo-dev, en cambio, sí funciona:

```
kubectl run prueba-red -n demo-dev --rm -i --restart=Never --image=curlimages/curl -- curl -s -m 5 http://demo-app.demo-dev
```

## Paso 10. Simulacro de incidente y post-mortem

Sigue [incident-drill-example.md](incident-drill-example.md). Vas a provocar errores y caídas, ver cómo saltan las alertas en Prometheus y Grafana y escribir el post-mortem con [postmortem-template.md](postmortem-template.md).

## Paso 11. Guardar tus cambios en GitHub

Si cambias algo en el Codespace (por ejemplo, el post-mortem):

```
git add -A && git commit -m "Post-mortem del simulacro" && git push
```

## Paso 12. Apagar (para no gastar horas gratis)

- Para borrar el cluster y liberar memoria: `./scripts/down.sh`. Para recrearlo otro día: `./scripts/up.sh`.
- Para apagar el Codespace: ve a https://github.com/codespaces, pulsa los tres puntos de tu Codespace y elige **Stop codespace**. Al volver, pulsa sobre él para encenderlo.
- Si no lo vas a usar en semanas, elige **Delete**. Tus archivos ya están en GitHub si hiciste el paso 11.

---

## Problemas frecuentes

| Qué pasa | Qué hacer |
|---|---|
| `kind: command not found` | El Codespace no terminó de prepararse. Ejecuta `bash .devcontainer/post-create.sh`. |
| `up.sh` se corta o da un timeout | Ejecuta `./scripts/up.sh` otra vez. |
| Un pod se queda en `Pending` | Falta CPU o memoria. Borra los entornos de prueba (`./scripts/cleanup_envs.py --apply`) o reinicia con `./scripts/down.sh` y `./scripts/up.sh`. |
| `/secret-check` da error | Comprueba que existe el secreto: `kubectl -n demo-dev get secret app-api-key`. Si no existe, ejecuta `./scripts/up.sh`. |
| No aparece "Open in Browser" | Abre la pestaña **PORTS** y pulsa el globo del puerto. |
| La imagen de ghcr.io sale como privada | Perfil > Packages > demo-app > Package settings > Change visibility > Public (opcional, para enseñarla). |
| Al subir archivos falta `.github` o `.devcontainer` | Arrastra esas carpetas otra vez desde "Add file" > "Upload files". |

## Qué parte es GCP y qué parte es local

El código Terraform para GCP (GKE privado, VPC, NAT, IAM, KMS, Secret Manager, Artifact Registry) sigue en `terraform/`. El pipeline lo valida en cada cambio, pero **no se aplica** porque requiere una cuenta de pago. En `terraform/gcp-reference/` tienes la guía y los workflows que usarías el día que tengas un proyecto de GCP.

| En GCP (código en terraform/) | En esta versión gratis |
|---|---|
| GKE privado | kind en el Codespace y en GitHub Actions |
| Secret Manager + Workload Identity | Secret de Kubernetes montado como fichero de solo lectura |
| Artifact Registry | ghcr.io (y la imagen local cargada en kind) |
| Despliegue con OIDC a GKE | Despliegue y pruebas en kind dentro del runner |
| Dataplane V2 (NetworkPolicy) | kindnet, que también aplica NetworkPolicy |

## Cómo contarlo en una entrevista (con honestidad sobre lo que se aplicó)

- Diseñé en Terraform una plataforma GKE privada (VPC, Cloud NAT, IAM de mínimo privilegio, KMS, Secret Manager), validada en CI. La parte ejecutable la monté en local con kind para tener un coste cero.
- Pipeline de GitHub Actions con acciones fijadas por SHA y permisos mínimos: valida IaC, Helm, shell y Python, despliega en un cluster efímero, ejecuta smoke tests y publica la imagen en ghcr.io.
- Chart de Helm propio con buenas prácticas: usuario no root, sistema de ficheros de solo lectura, sondas, PDB, NetworkPolicy y valores por entorno.
- Observabilidad con kube-prometheus-stack: ServiceMonitor, alertas, dashboard RED, y un simulacro de incidente con post-mortem.
- Reduje el trabajo manual con entornos de autoservicio con caducidad y limpieza automática.
