NOTA: guia de referencia para el dia que tengas un proyecto de GCP con facturacion. NO hace falta para la version gratuita (ver docs/GUIA_PASO_A_PASO.md).
Antes de usarla: copia bootstrap.sh a scripts/, terraform-apply.yml y deploy-gke.yml a .github/workflows/, y vuelve a poner en la app y en el chart la lectura desde Secret Manager con Workload Identity (esa version esta en gke-platform-sre-revisado.zip).

GUIA PASO A PASO (copiar y pegar)

Notas
- Usa Cloud Shell de GCP o un Linux/WSL con: gcloud, terraform, kubectl, helm, git, gh (GitHub CLI).
- Sustituye los valores entre <>.
- Coste aproximado: unos euros al dia con el cluster encendido. Destruye al terminar cada sesion.

PASO 0. Herramientas y login
gcloud auth login && gcloud auth application-default login && gh auth login
gcloud components install gke-gcloud-auth-plugin kubectl
(En Cloud Shell ya vienen instalados y este comando falla: omitelo.)

PASO 1. Proyecto GCP con facturacion
gcloud billing accounts list   (para ver tu <BILLING_ACCOUNT_ID>)
gcloud projects create <PROJECT_ID> && gcloud billing projects link <PROJECT_ID> --billing-account=<BILLING_ACCOUNT_ID>
gcloud config set project <PROJECT_ID>
gcloud auth application-default set-quota-project <PROJECT_ID>
(Sin esto, Terraform con tus credenciales de usuario puede fallar con "requires a quota project".)
(Crea una alerta de presupuesto de 10 EUR en la consola: Billing > Budgets & alerts)

PASO 2. Variables
export PROJECT_ID=<PROJECT_ID> GITHUB_REPO=<tu-usuario>/gke-platform-sre

PASO 3. Repositorio en GitHub
cd gke-platform-sre && chmod +x scripts/* && git init -b main && git add . && git commit -m "Initial platform" && gh repo create gke-platform-sre --private --source=. --remote=origin
(Todavia NO hagas push: si subes ahora, los workflows se lanzan sin variables ni infraestructura y fallan. El push es el paso 9.)

PASO 4. Bootstrap (estado remoto + OIDC para GitHub)
./scripts/bootstrap.sh
Copia y ejecuta los comandos "gh variable set ..." que imprime al final.

PASO 5. Entornos de GitHub (aprobacion manual para prod)
gh api -X PUT repos/$GITHUB_REPO/environments/dev && gh api -X PUT repos/$GITHUB_REPO/environments/production
En GitHub > Settings > Environments > production > Required reviewers: anadete a ti.

PASO 6. Crear la infraestructura (primera vez en local)
cd terraform && cp terraform.tfvars.example terraform.tfvars
Edita terraform.tfvars con tu project_id y github_repo.
terraform init -backend-config="bucket=${PROJECT_ID}-tfstate" && terraform apply
Tarda 10-15 minutos. Al acabar:
$(terraform output -raw get_credentials)
kubectl get nodes
terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=darwin_amd64
cd ..
git add terraform/.terraform.lock.hcl && git commit -m "Add Terraform provider lock file"
(El lock fija las versiones de los providers para que CI use las mismas que tu. Vuelve a la raiz del repo: los pasos siguientes usan rutas relativas a ella.)

PASO 7. Secreto en Secret Manager (el valor no va a Terraform)
printf 'valor-de-prueba' | gcloud secrets versions add app-api-key --data-file=-

PASO 8. Observabilidad
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts && helm repo update
helm upgrade --install kube-prometheus-stack prometheus-community/kube-prometheus-stack -n monitoring --create-namespace -f monitoring/kube-prometheus-stack-values.yaml --set grafana.adminPassword="$(openssl rand -base64 18)"
kubectl apply -f monitoring/dashboard-configmap.yaml
(Si necesitas la contrasena: kubectl -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d)

PASO 9. Desplegar la app con el pipeline
git push -u origin main
El primer push incluye terraform/ y app/, asi que lanza los dos workflows. En GitHub > Actions: terraform (el plan no deberia cambiar nada; aprueba production) y deploy (aprueba production para prod).
Para relanzar un despliegue sin cambios: gh workflow run deploy.yml
(Un commit vacio NO sirve: los workflows filtran por rutas y un commit vacio no toca ninguna.)

PASO 10. Probar
kubectl -n demo-dev get pods
kubectl -n demo-dev port-forward svc/demo-app 8080:80 &
curl localhost:8080/ && curl localhost:8080/secret-check
Grafana: kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3000:80  (usuario admin)

PASO 11. Entorno de autoservicio y limpieza
./scripts/new_env.sh prueba1 2 tu-nombre
./scripts/cleanup_envs.py --project $PROJECT_ID
./scripts/cleanup_envs.py --project $PROJECT_ID --apply

PASO 12. Simulacro de incidente y post-mortem
Sigue docs/incident-drill-example.md y rellena docs/postmortem-template.md.

PASO 13. Apagar (importante para el coste)
terraform -chdir=terraform destroy
(El bucket de estado y el pool de GitHub se quedan; cuestan practicamente nada.)

PROBLEMAS FRECUENTES
- "terraform fmt -check" falla en CI: ejecuta terraform fmt -recursive y haz commit.
- Error de cuota o API: espera 2 minutos y repite terraform apply.
- "Cloud KMS ... permission denied" al crear el cluster: los permisos IAM tardan en propagarse; espera 1-2 minutos y repite terraform apply.
- Pod en ImagePullBackOff: el pipeline de deploy aun no ha subido la imagen; revisa Actions.
- /secret-check devuelve 500: falta el paso 7 o el binding de Workload Identity (revisa el namespace).
- Nodos Spot desaparecen: es normal; Kubernetes reprograma los pods.

COMO LO CONTARAS EN LA ENTREVISTA (ideas para el CV)
- Disene y automatice con Terraform una plataforma GKE privada en GCP (VPC, NAT, IAM de minimo privilegio, KMS, Secret Manager).
- Pipelines CI/CD en GitHub Actions con OIDC/Workload Identity Federation, acciones fijadas por SHA y aprobacion manual para produccion.
- Observabilidad con Prometheus/Grafana, alertas y simulacros de incidentes con post-mortem.
- Automatice entornos de autoservicio con caducidad para reducir toil.
