# Instalación-de-CMS-en-arquitectura-de-4-capas-en-alta-disponibilidad
Francisco Javier Díaz Garrón  
13/12/2026  
ASIR 2º  

## Índice

1. [Introducción, esquema e infraestructura](#1-introducción-esquema-e-infraestructura)
2. [Scripts de aprovisionamiento y configuración](#2-scripts-de-aprovisionamiento-y-configuración)
   - [2.1. Configuración de las máquinas virtuales (`Vagrantfile`, `.gitignore` y `.env.example`)](#21-configuración-de-las-máquinas-virtuales-vagrantfile-gitignore-y-envexample)
   - [2.2. Script del clúster MariaDB Galera (`provision/galera.sh`)](#22-script-del-clúster-mariadb-galera-provisiongalerash)
   - [2.3. Script del balanceador de base de datos (`provision/haproxy.sh`)](#23-script-del-balanceador-de-base-de-datos-provisionhaproxysh)
   - [2.4. Script del servidor NFS y PHP-FPM (`provision/nfs_php.sh`)](#24-script-del-servidor-nfs-y-php-fpm-provisionnfs_phpsh)
   - [2.5. Script de los servidores web (`provision/webserver.sh`)](#25-script-de-los-servidores-web-provisionwebserversh)
   - [2.6. Script del balanceador de carga (`provision/balancer.sh`)](#26-script-del-balanceador-de-carga-provisionbalancersh)
3. [Comprobaciones de funcionamiento](#3-comprobaciones-de-funcionamiento)
4. [Cómo volver a arrancar el clúster Galera después de apagar todas las máquinas](#4-cómo-volver-a-arrancar-el-clúster-galera-después-de-apagar-todas-las-máquinas)
5. [Problemas encontrados y cómo se resolvieron](#5-problemas-encontrados-y-cómo-se-resolvieron)
6. [Bibliografía](#6-bibliografía)

## 1. Introducción, esquema e infraestructura  

En esta práctica se ha desplegado el sistema de gestión de contenidos WordPress sobre una infraestructura en alta disponibilidad dividida en 4 capas, automatizando por completo la creación y configuración de las 8 máquinas virtuales mediante Vagrant y VirtualBox con imágenes de Debian 12 (Bookworm) para que al ejecutar `vagrant up` quede todo operativo sin hacer nada manual.  

Debido a que el equipo anfitrión cuenta con 8 GB de memoria RAM, se ha ajustado la memoria de los nodos del clúster de base de datos a 768 MB cada uno y a 512 MB en las cinco máquinas restantes, garantizando la estabilidad del sistema durante la ejecución simultánea de las 8 máquinas.  

### Esquema de la arquitectura de 4 capas  

### Esquema de la arquitectura de 4 capas

```
                       [ Usuario / Navegador ]
                                  │
                        http://localhost:8080
                                  ▼
  CAPA 1 (Pública)    ┌────────────────────────┐
                      │ balanceadorFrancisco   │  192.168.50.10 (Nginx LB)
                      └───────────┬────────────┘
                                  │ (Red interna: red_ha)
                    ┌─────────────┴─────────────┐
                    ▼                           ▼
  CAPA 2 (Web)  ┌───────────┐               ┌───────────┐
                │serverweb1 │ 192.168.50.21 │serverweb2 │ 192.168.50.22
                └─────┬─────┘               └─────┬─────┘
                      │ (NFS + FastCGI TCP :9000) │
                      └─────────────┬─────────────┘
                                    ▼
  CAPA 2 (App)            ┌───────────────────┐
                          │ serverNFS         │  192.168.50.25 (NFS + PHP-FPM)
                          └─────────┬─────────┘
                                    │ (MySQL TCP :3306)
                                    ▼
  CAPA 3 (Proxy)          ┌───────────────────┐
                          │ proxyBBDD         │  192.168.50.30 (HAProxy)
                          └─────────┬─────────┘
                                    │ (Balanceo Round-Robin)
                  ┌─────────────────┼─────────────────┐
                  ▼                 ▼                 ▼
  CAPA 4 (Datos) ┌───────────┐   ┌───────────┐   ┌───────────┐
                 │serverdatos│   │serverdatos2│  │serverdatos3│
                 │192.168.50.41  │192.168.50.42  │192.168.50.43
                 └───────────┴───┴───────────┴───┴───────────┘
                         (Clúster MariaDB Galera)
```

### Direccionamiento IP y recursos asignados  

| Capa | Rol en la arquitectura | Hostname | IP Red Interna (`red_ha`) | Puertos expuestos | RAM |
| :--- | :--- | :--- | :---: | :---: | :---: |
| **Capa 1** | Balanceador de carga Nginx | `balanceadorFranciscoJavier` | `192.168.50.10` | `8080 -> 80` (Anfitrión) | 512 MB |
| **Capa 2** | Servidor Web Nginx 1 | `serverweb1FranciscoJavier` | `192.168.50.21` | Ninguno (solo red interna) | 512 MB |
| **Capa 2** | Servidor Web Nginx 2 | `serverweb2FranciscoJavier` | `192.168.50.22` | Ninguno (solo red interna) | 512 MB |
| **Capa 2** | Servidor NFS + PHP-FPM | `serverNFSFranciscoJavier` | `192.168.50.25` | Ninguno (solo red interna) | 512 MB |
| **Capa 3** | Balanceador BBDD HAProxy | `proxyBBDDFranciscoJavier` | `192.168.50.30` | Ninguno (solo red interna) | 512 MB |
| **Capa 4** | Nodo Galera 1 (Bootstrap) | `serverdatosFranciscoJavier` | `192.168.50.41` | Ninguno (solo red interna) | 768 MB |
| **Capa 4** | Nodo Galera 2 | `serverdatos2FranciscoJavier` | `192.168.50.42` | Ninguno (solo red interna) | 768 MB |
| **Capa 4** | Nodo Galera 3 | `serverdatos3FranciscoJavier` | `192.168.50.43` | Ninguno (solo red interna) | 768 MB |

### Puesta en marcha desde el repositorio  
Para evitar exponer contraseñas reales en GitHub, el repositorio incluye la plantilla `.env.example`. Para desplegar la infraestructura tras clonar el repositorio basta con ejecutar:  

```bash
cp .env.example .env
vagrant up
```

## 2. Scripts de aprovisionamiento y configuración  

### 2.1. Configuración de las máquinas virtuales (`Vagrantfile`, `.gitignore` y `.env.example`)  

#### Vagrantfile  
* `Vagrant.configure("2") do |config|` --> Esta línea indica el inicio de la configuración de Vagrant utilizando la versión 2 de su sintaxis.  
* `config.vm.box = "debian/bookworm64"` --> Esta línea indica a Vagrant que debe descargar y utilizar la imagen base oficial de Debian 12 (Bookworm) de 64 bits para todas las máquinas.  
* `nodos = [ { id: "datos1", name: "serverdatosFranciscoJavier", ip: "192.168.50.41", role: "bootstrap" }, ... ]` --> Esta línea crea una lista (array) con los datos identificativos, nombres de host, direcciones IP y roles de los tres nodos del clúster de base de datos, colocándolos en primer lugar para que se creen antes que el resto de capas.  
* `nodos.each do |nodo|` --> Esta línea inicia un bucle que recorre la lista anterior para definir automáticamente cada una de las tres máquinas de base de datos sin repetir código.  
* `config.vm.define nodo[:id] do |db|` --> Esta línea define cada máquina virtual en Vagrant con su identificador (`datos1`, `datos2`, `datos3`).  
* `db.vm.hostname = nodo[:name]` --> Esta línea asigna el nombre de host (hostname) requerido a cada nodo dentro de Debian.  
* `db.vm.network "private_network", ip: nodo[:ip], virtualbox__intnet: "red_ha"` --> Esta línea conecta la máquina a una red interna aislada de VirtualBox llamada `red_ha` con su IP fija, impidiendo el acceso directo desde el ordenador anfitrión.  
* `db.vm.provider "virtualbox" do |vb|` --> Esta línea abre el bloque de configuración específico para el proveedor VirtualBox.  
* `vb.name = nodo[:name]` --> Esta línea asigna el nombre visible que tendrá la máquina en la interfaz de VirtualBox.  
* `vb.memory = "768"` --> Esta línea asigna 768 MB de memoria RAM a cada nodo del clúster Galera para optimizar el consumo en el equipo anfitrión.  
* `vb.cpus = 1` --> Esta línea asigna 1 núcleo de procesador virtual a la máquina.  
* `db.vm.provision "shell", path: "provision/galera.sh", args: [nodo[:ip], nodo[:role]]` --> Esta línea ejecuta el script `galera.sh` pasándole como argumentos la IP de ese nodo y su función (`bootstrap` o `join`).  
* `config.vm.define "proxybbdd" do |px|` --> Esta línea define la máquina virtual del balanceador de base de datos HAProxy (`proxyBBDDFranciscoJavier`) en la IP `192.168.50.30` con 512 MB de RAM y ejecuta `provision/haproxy.sh`.  
* `config.vm.define "nfs" do |nfs|` --> Esta línea define la máquina virtual del servidor compartido NFS y motor PHP-FPM (`serverNFSFranciscoJavier`) en la IP `192.168.50.25` con 512 MB de RAM y ejecuta `provision/nfs_php.sh`.  
* `webs = [ { id: "web1", name: "serverweb1FranciscoJavier", ip: "192.168.50.21" }, ... ]` y `webs.each do |w|` --> Este bloque recorre y define los dos servidores web Nginx en las IPs `192.168.50.21` y `192.168.50.22` con 512 MB de RAM cada uno, ejecutando en ambos el mismo script `provision/webserver.sh`.  
* `config.vm.define "balanceador" do |bal|` --> Esta línea define la máquina virtual del balanceador frontal (`balanceadorFranciscoJavier`) en la IP `192.168.50.10` con 512 MB de RAM y ejecuta `provision/balancer.sh`.  
* `bal.vm.network "forwarded_port", guest: 80, host: 8080` --> Esta línea se aplica exclusivamente en el balanceador frontal, mapeando el puerto 80 de Nginx al puerto 8080 de la máquina anfitriona para poder acceder a WordPress desde el navegador.  

#### Ficheros .gitignore y .env.example  
* `.env` (en `.gitignore`) --> Esta línea indica a Git que ignore el fichero `.env` para no subir nunca contraseñas reales al repositorio público de GitHub.  
* `.vagrant/` (en `.gitignore`) --> Esta línea excluye la carpeta interna donde Vagrant guarda los discos y metadatos de las máquinas virtuales.  
* `*.log` (en `.gitignore`) --> Esta línea evita que se suban archivos de registro temporal al repositorio.  
* `DB_NAME`, `DB_USER`, `DB_PASS`, `HAPROXY_USER`, `CLUSTER_NAME` (en `.env.example`) --> Estas variables almacenan los parámetros de ejemplo de la base de datos, el usuario de WordPress, el usuario de comprobación de HAProxy y el nombre del clúster Galera.  
* `WP_TITLE`, `WP_ADMIN_USER`, `WP_ADMIN_PASS`, `WP_ADMIN_EMAIL` (en `.env.example`) --> Estas variables definen el título personalizado del sitio web y las credenciales del administrador de WordPress.  

### 2.2. Script del clúster MariaDB Galera (`provision/galera.sh`)  

* `#!/bin/bash` --> Esta línea del script indica al sistema que el archivo debe ejecutarse utilizando el intérprete de comandos Bash.  
* `export DEBIAN_FRONTEND=noninteractive` --> Esta línea permite que la instalación de paquetes sea no interactiva, evitando que se detenga esperando confirmación del usuario.  
* `source /vagrant/.env` --> Esta línea carga en memoria todas las variables definidas en el fichero `.env`.  
* `MI_IP=$1` --> Esta línea guarda en la variable `MI_IP` el primer parámetro recibido desde el `Vagrantfile` (la dirección IP interna del nodo).  
* `ROL=$2` --> Esta línea guarda en la variable `ROL` el segundo parámetro recibido (`bootstrap` para el primer nodo o `join` para los nodos 2 y 3).  
* `apt-get update -y` --> Esta línea sirve para actualizar la lista de paquetes y versiones disponibles en los repositorios de Debian 12.  
* `apt-get install -y mariadb-server galera-4 rsync` --> Esta línea instala sin pedir confirmación el servidor de bases de datos MariaDB, el proveedor de replicación síncrona Galera 4 y la herramienta `rsync` necesaria para sincronizar los datos entre nodos.  
* `cat << EOF > /etc/mysql/mariadb.conf.d/60-galera.cnf` --> Esta línea crea el archivo de configuración del clúster Galera volcando en su interior todas las directivas hasta `EOF`:  
  * `[mysqld]` --> Indica que los parámetros siguientes pertenecen al demonio servidor de MariaDB.  
  * `bind-address = ${MI_IP}` --> Obliga a MariaDB a escuchar exclusivamente en la dirección IP de la red interna `red_ha`.  
  * `binlog_format = ROW` --> Establece el formato de registro binario por filas, requisito obligatorio para la replicación síncrona de Galera.  
  * `default-storage-engine = InnoDB` --> Define InnoDB como motor de almacenamiento transaccional predeterminado.  
  * `innodb_autoinc_lock_mode = 2` --> Configura el modo de bloqueo intercalado para permitir inserciones simultáneas en todos los nodos sin conflictos de claves primarias.  
  * `wsrep_on = ON` --> Activa la replicación síncrona de escritura (*Write-Set Replication*).  
  * `wsrep_provider = /usr/lib/galera/libgalera_smm.so` --> Indica la ruta de la librería compartida del proveedor Galera en Debian 12.  
  * `wsrep_cluster_name = "${CLUSTER_NAME}"` --> Asigna el nombre común del clúster definido en `.env` para que los tres nodos se reconozcan entre sí.  
  * `wsrep_cluster_address = "gcomm://192.168.50.41,192.168.50.42,192.168.50.43"` --> Especifica las direcciones IP de todos los nodos que componen el clúster.  
  * `wsrep_node_address = "${MI_IP}"` --> Indica la dirección IP propia con la que este nodo se anuncia al resto del clúster.  
  * `wsrep_sst_method = rsync` --> Define `rsync` como método de transferencia completa de estado (*State Snapshot Transfer*) cuando un nodo nuevo se incorpora al clúster.  
* `systemctl stop mariadb` --> Esta línea detiene el servicio MariaDB antes de inicializar o unir el nodo al clúster.  
* `if [ "$ROL" = "bootstrap" ]; then` --> Esta condición comprueba si el nodo actual es el primero (datos1), encargado de inicializar el clúster.  
* `galera_new_cluster` --> Esta línea arranca el servicio MariaDB creando un nuevo clúster primario en el nodo 1.  
* `mysql -e "CREATE DATABASE IF NOT EXISTS ${DB_NAME} DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"` --> Esta línea crea la base de datos `wordpress` con codificación UTF-8 completa si no existía previamente.  
* `mysql -e "CREATE USER IF NOT EXISTS '${DB_USER}'@'192.168.50.30' IDENTIFIED BY '${DB_PASS}';"` --> Esta línea crea el usuario de WordPress restringiendo su acceso exclusivamente desde la IP del balanceador HAProxy (`192.168.50.30`), bloqueando cualquier conexión directa a los nodos.  
* `mysql -e "GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'192.168.50.30';"` --> Esta línea concede permisos totales al usuario de WordPress únicamente sobre su base de datos.  
* `mysql -e "CREATE USER IF NOT EXISTS '${HAPROXY_USER}'@'192.168.50.30';"` --> Esta línea crea el usuario auxiliar utilizado para comprobaciones desde HAProxy.  
* `mysql -e "FLUSH PRIVILEGES;"` --> Esta línea recarga la tabla de privilegios de MariaDB para que los permisos entren en vigor al instante.  
* `else systemctl start mariadb fi` --> Si el nodo es el 2 o el 3 (`join`), inicia MariaDB de forma estándar para que se conecte automáticamente al clúster ya iniciado por el nodo 1 y replique todos los datos.  
* `systemctl enable mariadb` --> Esta línea habilita el servicio MariaDB en el arranque automático del sistema.  

### 2.3. Script del balanceador de base de datos (`provision/haproxy.sh`)  

* `#!/bin/bash` --> Esta línea del script indica al sistema que el archivo debe ejecutarse utilizando el intérprete de comandos Bash.  
* `export DEBIAN_FRONTEND=noninteractive` --> Esta línea permite que la instalación de paquetes sea no interactiva, evitando que se detenga esperando confirmación del usuario.  
* `source /vagrant/.env` --> Esta línea carga en memoria las variables de entorno definidas en el fichero `.env`.  
* `apt-get update -y` --> Esta línea sirve para actualizar la lista de paquetes y versiones disponibles en los repositorios de Debian 12.  
* `apt-get install -y haproxy` --> Esta línea instala sin pedir confirmación el balanceador de carga TCP/HTTP HAProxy.  
* `cat << EOF > /etc/haproxy/haproxy.cfg` --> Esta línea sobrescribe el fichero de configuración principal de HAProxy volcando en su interior todas las directivas hasta `EOF`:  
  * `global` --> Abre la sección de parámetros globales del demonio HAProxy.  
  * `log /dev/log local0` --> Envía los registros de actividad de HAProxy al servicio syslog local del sistema.  
  * `maxconn 2048` --> Establece un límite máximo de 2048 conexiones simultáneas.  
  * `defaults` --> Abre la sección con los valores por defecto que heredarán tanto el frontend como el backend.  
  * `mode tcp` --> Configura HAProxy en modo TCP (capa 4) para reenviar directamente el tráfico binario del protocolo MySQL/MariaDB.  
  * `option tcplog` --> Activa el formato detallado de registros para conexiones TCP.  
  * `timeout connect 5s`, `timeout client 30s` y `timeout server 30s` --> Definen los tiempos máximos de espera (en segundos) para establecer conexión y mantener inactivos al cliente y al servidor.  
  * `frontend mysql_front` --> Define el punto de entrada donde HAProxy recibe las peticiones de base de datos.  
  * `bind 192.168.50.30:3306` --> Hace que HAProxy escuche exclusivamente en su IP de la red interna `red_ha` en el puerto estándar de MariaDB (`3306`).  
  * `default_backend galera_back` --> Indica que todo el tráfico recibido en este puerto debe enviarse al grupo de servidores llamado `galera_back`.  
  * `backend galera_back` --> Define el grupo de servidores reales que atenderán las consultas de base de datos.  
  * `balance roundrobin` --> Configura el algoritmo de reparto equitativo *Round-Robin* para turnar las conexiones entre los tres nodos del clúster.  
  * `option tcp-check` --> Activa la comprobación de salud TCP para verificar que el puerto `3306` de cada nodo responde correctamente.  
  * `server datos1 192.168.50.41:3306 check inter 2s rise 2 fall 3` (y las mismas líneas para `datos2` y `datos3`) --> Declara cada nodo del clúster Galera y comprueba su estado cada 2 segundos; si un nodo falla 3 veces seguidas, HAProxy lo marca como caído y deja de enviarle conexiones hasta que vuelva a responder 2 veces seguidas.  
* `systemctl restart haproxy` --> Esta línea reinicia el servicio HAProxy para aplicar la nueva configuración.  
* `systemctl enable haproxy` --> Esta línea habilita el servicio HAProxy para que arranque automáticamente al iniciar la máquina virtual.  

### 2.4. Script del servidor NFS y PHP-FPM (`provision/nfs_php.sh`)  

* `#!/bin/bash` y `export DEBIAN_FRONTEND=noninteractive` --> Estas líneas definen el intérprete Bash y el modo de instalación sin preguntas.  
* `source /vagrant/.env` --> Esta línea carga las variables de entorno con los datos de la base de datos y la configuración de WordPress.  
* `apt-get update -y` --> Esta línea actualiza los repositorios de paquetes de Debian 12.  
* `apt-get install -y nfs-kernel-server curl unzip mariadb-client php-fpm php-mysql php-curl php-gd php-mbstring php-xml php-xmlrpc php-soap php-intl php-zip` --> Esta línea instala sin confirmación el servidor NFS, `curl`, `unzip`, el cliente MariaDB, el motor PHP-FPM 8.2 y todas las extensiones de PHP que necesita WordPress.  
* `sed -i 's|^listen = .*|listen = 192.168.50.25:9000|' /etc/php/8.2/fpm/pool.d/www.conf` --> Esta línea modifica la configuración de PHP-FPM para que escuche por red mediante un **socket TCP** en `192.168.50.25:9000` en lugar de un socket Unix local, permitiendo que los dos servidores web le envíen código PHP.  
* `sed -i 's|^;listen.allowed_clients = .*|listen.allowed_clients = 192.168.50.21,192.168.50.22|' /etc/php/8.2/fpm/pool.d/www.conf` --> Esta línea restringe el acceso al motor PHP-FPM para que acepte peticiones exclusivamente desde las direcciones IP de `serverweb1` y `serverweb2`.  
* `systemctl restart php8.2-fpm` y `systemctl enable php8.2-fpm` --> Estas líneas reinician PHP-FPM para aplicar la escucha TCP y lo habilitan en el arranque automático.  
* `if [ ! -f /usr/local/bin/wp ]; then ... fi` --> Este bloque comprueba si WP-CLI ya está instalado para no descargarlo dos veces; si no existe, descarga `wp-cli.phar`, le da permisos de ejecución (`chmod +x`) y lo mueve a `/usr/local/bin/wp`.  
* `mkdir -p /var/www/html/wordpress` y `cd /var/www/html/wordpress` --> Estas líneas crean la carpeta donde se alojarán los archivos de WordPress y sitúan el directorio de trabajo dentro de ella.  
* `if [ ! -f wp-config.php ]; then ... fi` --> Este bloque garantiza que la instalación de WordPress solo se ejecute la primera vez, haciendo que el script se pueda volver a ejecutar sin duplicar configuración:  
  * `wp core download --allow-root` --> Descarga los archivos base de WordPress en la carpeta actual.  
  * `wp config create --dbname="$DB_NAME" --dbuser="$DB_USER" --dbpass="$DB_PASS" --dbhost="192.168.50.30" --allow-root` --> Genera el archivo `wp-config.php` configurando como servidor de base de datos la IP del balanceador **HAProxy (`192.168.50.30`)**.  
  * `wp config set HTTP_HOST "\$_SERVER['HTTP_X_FORWARDED_HOST'] ?? \$_SERVER['HTTP_HOST']" --raw --allow-root` --> Adapta `wp-config.php` para que WordPress trabaje correctamente detrás de un balanceador inverso.  
  * `wp core install --url="http://localhost:8080" --title="$WP_TITLE" --admin_user="$WP_ADMIN_USER" --admin_password="$WP_ADMIN_PASS" --admin_email="$WP_ADMIN_EMAIL" --skip-email --allow-root` --> Ejecuta la instalación desatendida de WordPress configurando el título personalizado con mi nombre y el usuario administrador.  
  * `wp language core install es_ES --allow-root` y `wp site switch-language es_ES --allow-root` --> Descarga e instala el paquete de idioma español y lo activa como idioma del sitio.  
  * `wp theme install astra --activate --allow-root` --> Descarga, instala y activa el tema Astra en sustitución del tema predeterminado.  
  * `wp post create --post_type=post --post_title="Entrada en Alta Disponibilidad" ... --post_status=publish --allow-root` --> Crea y publica automáticamente una entrada inicial en el blog.  
* `chown -R www-data:www-data /var/www/html/wordpress` --> Esta línea asigna al usuario y grupo `www-data` como propietarios de toda la carpeta de WordPress.  
* `chmod -R 644 /var/www/html/wordpress` y `chmod -R +X /var/www/html/wordpress` --> Estas dos líneas establecen permisos `644` para los ficheros y `755` para los directorios.  
* `chmod 640 /var/www/html/wordpress/wp-config.php` --> Esta línea restringe los permisos de `wp-config.php` a `640` para proteger las credenciales de conexión.  
* `cat << EOF > /etc/exports` con `/var/www/html/wordpress 192.168.50.21(rw,sync,no_subtree_check,root_squash) 192.168.50.22(rw,sync,no_subtree_check,root_squash)` --> Esta línea configura el servidor NFS para exportar la carpeta de WordPress exclusivamente a los dos servidores web con permisos de lectura y escritura (`rw`) y la opción `root_squash` activada por seguridad.  
* `exportfs -ra` --> Esta línea recarga y aplica inmediatamente la tabla de recursos exportados por NFS.  
* `systemctl restart nfs-kernel-server` y `systemctl enable nfs-kernel-server` --> Estas líneas reinician el servicio NFS y lo habilitan en el arranque del sistema.  

### 2.5. Script de los servidores web (`provision/webserver.sh`)  

* `#!/bin/bash` y `export DEBIAN_FRONTEND=noninteractive` --> Estas líneas definen el intérprete Bash y el modo de instalación sin preguntas.  
* `apt-get update -y` y `apt-get install -y nginx nfs-common` --> Estas líneas actualizan los repositorios e instalan el servidor web Nginx y las utilidades cliente de NFS en serverweb1 y serverweb2.  
* `mkdir -p /var/www/html/wordpress` --> Esta línea crea el punto de montaje local donde aparecerá la carpeta compartida por NFS.  
* `grep -q "192.168.50.25:/var/www/html/wordpress" /etc/fstab || echo "192.168.50.25:/var/www/html/wordpress /var/www/html/wordpress nfs defaults,_netdev 0 0" >> /etc/fstab` --> Esta línea comprueba si el montaje ya existe en `/etc/fstab` (evitando duplicados al reejecutar) y lo añade con `_netdev` para que el sistema monte automáticamente la carpeta de WordPress desde `serverNFS` cada vez que arranque tras levantar la red.  
* `mount -a` --> Esta línea monta de inmediato el directorio compartido desde serverNFS.  
* `rm -f /etc/nginx/sites-enabled/default` --> Esta línea elimina la configuración del sitio por defecto de Nginx.  
* `cat << 'EOF' > /etc/nginx/sites-available/wordpress` --> Esta línea crea el archivo de configuración del servidor virtual en Nginx:  
  * `listen 80;` y `server_name _;` --> Configura Nginx para escuchar peticiones HTTP en el puerto 80.  
  * `root /var/www/html/wordpress;` e `index index.php index.html;` --> Establece como raíz web la carpeta montada por NFS y define `index.php` como archivo principal.  
  * `add_header X-Backend-Server $hostname always;` --> Añade en cada respuesta HTTP una cabecera personalizada (`X-Backend-Server`) con el nombre de host del servidor web que atendió la petición (`serverweb1FranciscoJavier` o `serverweb2FranciscoJavier`).  
  * `set_real_ip_from 192.168.50.10;` y `real_ip_header X-Forwarded-For;` --> Configura Nginx para confiar en la IP del balanceador y sustituirla por la IP real del cliente visitante en sus registros de acceso.  
  * `location / { try_files $uri $uri/ /index.php?$args; }` --> Gestiona las URLs amigables de WordPress.  
  * `location ~ \.php$` con `include snippets/fastcgi-php.conf;` y `fastcgi_pass 192.168.50.25:9000;` --> Envía la ejecución de todos los archivos PHP al motor PHP-FPM remoto que escucha por TCP en `serverNFS` 192.168.50.25:9000.  
* `ln -sf /etc/nginx/sites-available/wordpress /etc/nginx/sites-enabled/` --> Esta línea habilita el sitio de WordPress mediante un enlace simbólico.  
* `nginx -t && systemctl restart nginx` --> Esta línea comprueba que la sintaxis de Nginx sea correcta y reinicia el servicio.  
* `systemctl enable nginx` --> Esta línea activa el servicio Nginx en el arranque automático del sistema.  

### 2.6. Script del balanceador de carga (`provision/balancer.sh`)  

* `#!/bin/bash` y `export DEBIAN_FRONTEND=noninteractive` --> Estas líneas inician el script en Bash en modo no interactivo.  
* `apt-get update -y` y `apt-get install -y nginx` --> Estas líneas actualizan los repositorios e instalan Nginx para desempeñar la función de balanceador de carga inverso en la capa frontal.  
* `cat << 'EOF' > /etc/nginx/conf.d/log_backend.conf` con `log_format upstreamlog '$remote_addr - $remote_user [$time_local] "$request" $status $body_bytes_sent -> Backend: $upstream_addr ($upstream_http_x_backend_server)';` --> Esta línea define un formato de registro personalizado llamado `upstreamlog` que guarda en cada petición la IP y el nombre de host del servidor backend (`$upstream_addr` y `$upstream_http_x_backend_server`) al que se envió el tráfico.  
* `rm -f /etc/nginx/sites-enabled/default` --> Esta línea elimina el sitio web por defecto de Nginx.  
* `cat << 'EOF' > /etc/nginx/sites-available/balanceador` --> Esta línea configura el balanceo de carga inverso:  
  * `upstream backend_webs` --> Define el grupo de servidores web entre los que se repartirán las peticiones.  
  * `server 192.168.50.21 max_fails=2 fail_timeout=5s;` y `server 192.168.50.22 max_fails=2 fail_timeout=5s;` --> Añade ambos servidores web en reparto *Round-Robin* y configura la tolerancia a fallos: si uno de los servidores falla 2 veces seguidas, deja de recibir tráfico durante 5 segundos mientras el otro asume todas las peticiones.  
  * `listen 80;` y `server_name _;` --> Configura el balanceador para recibir tráfico HTTP en el puerto 80 (mapeado al `8080` del anfitrión).  
  * `access_log /var/log/nginx/access.log upstreamlog;` --> Asigna el formato de log personalizado al archivo de registros de acceso del balanceador.  
  * `location /` con `proxy_pass http://backend_webs;` --> Reenvía todas las peticiones entrantes al grupo de servidores backend.  
  * `proxy_set_header Host $http_host;`, `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Host` y `X-Forwarded-Proto` --> Reenvía las cabeceras HTTP originales del visitante hacia los servidores web para que registren su IP real y conserven el puerto `:8080` en las URLs.  
* `ln -sf /etc/nginx/sites-available/balanceador /etc/nginx/sites-enabled/` --> Esta línea habilita la configuración del balanceador mediante un enlace simbólico.  
* `nginx -t && systemctl restart nginx` --> Esta línea verifica que la configuración de Nginx sea válida y reinicia el servicio.  
* `systemctl enable nginx` --> Esta línea habilita Nginx en el arranque automático de la máquina virtual.  

## 3. Comprobaciones de funcionamiento  

Una vez finalizado el despliegue automático mediante `vagrant up`, se verificó el correcto funcionamiento de toda la infraestructura de 4 capas mediante las siguientes pruebas:  

* **Estado de las 8 máquinas virtuales (`vagrant status`), puerto mapeado únicamente en el balanceador (`vagrant port balanceador`) y conectividad mediante `ping` en la red interna:**  

![Estado de máquinas, puertos](Imágenes/Captura1.png)  
![Comprobación de ping](Imágenes/Captura2.png)  

* **Verificación del montaje del sistema de archivos compartido por NFS en `serverweb1` y `serverweb2` (`df -h`):**  

![Montaje NFS en servidores web](Imágenes/Captura3.png)  

* **Comprobación de PHP-FPM escuchando en el socket TCP `192.168.50.25:9000` en `serverNFS` (`ss -tlnp`):**  

![PHP-FPM escuchando en puerto TCP 9000](Imágenes/Captura4.png)  

* **Estado del clúster MariaDB Galera en los tres nodos (`wsrep_cluster_size = 3`, `Primary` y `Synced`):**  

![Estado del clúster Galera en los 3 nodos](Imágenes/Captura5.png)  

* **Reparto de consultas SQL en HAProxy (`192.168.50.30`) alternando entre `serverdatos`, `serverdatos2` y `serverdatos3`, y bloqueo de conexión directa a un nodo (`Access denied`):**  

![Reparto de conexiones en HAProxy y bloqueo directo](Imágenes/Captura6.png)  

* **Acceso a WordPress desde el equipo anfitrión en `http://localhost:8080` con el título personalizado y la entrada publicada:**  

![Portada de WordPress en alta disponibilidad](Imágenes/Captura7.png)  

* **Alternancia de cabeceras `X-Backend-Server`, registro del servidor elegido en `/var/log/nginx/access.log` del balanceador y replicación de una imagen subida en ambos servidores web mediante NFS:**  

![Alternancia de servidores y log del balanceador](Imágenes/Captura8.png)  
  

* **Prueba de alta disponibilidad y tolerancia a fallos:** tras detener `serverweb1` (`vagrant halt web1`) la aplicación continuó sirviendo peticiones desde `serverweb2`, y tras detener `serverdatos3` (`vagrant halt datos3`), publicar una nueva entrada y volver a encenderlo (`vagrant up datos3`), el nodo sincronizó automáticamente todas las entradas del clúster:  

![Tolerancia a fallos y replicación en datos3](Imágenes/Captura9.png)  
![Tolerancia a fallos y replicación en datos3](Imágenes/Captura10.png)  
![Tolerancia a fallos y replicación en datos3](Imágenes/Captura11.png)  
![Tolerancia a fallos y replicación en datos3](Imágenes/Captura12.png)  


## 4. Cómo volver a arrancar el clúster Galera después de apagar todas las máquinas  

En un clúster MariaDB Galera, cuando se apagan todos los nodos a la vez vagrant halt, por seguridad ningún nodo inicia automáticamente al encenderse porque ninguno sabe si otro nodo tiene datos más recientes que él (protección contra Split-Brain).  

Para volver a levantar el clúster correctamente tras un apagado completo de todas las máquinas se deben seguir estos pasos:  

1. **Encender todas las máquinas virtuales:**  
   ```bash
   vagrant up
   ```
   *(Las máquinas arrancarán, pero el servicio `mariadb` quedará detenido en los tres nodos de datos).*  
2. **Identificar el último nodo en apagarse (el más actualizado):**  
   Se accede por SSH a cada nodo (`datos1`, `datos2`, `datos3`) y se revisa el fichero `/var/lib/mysql/grastate.dat`:  
   ```bash
   sudo cat /var/lib/mysql/grastate.dat
   ```
   El nodo que tenga el número de secuencia (`seqno`) más alto —o aquel que muestre `safe_to_bootstrap: 1`— es el que debe iniciar el clúster. Si todos muestran `safe_to_bootstrap: 0`, se edita dicho archivo en el nodo con el `seqno` más alto (por ejemplo `datos1`) cambiando ese valor a `1`:  
   ```bash
   sudo sed -i 's/safe_to_bootstrap: 0/safe_to_bootstrap: 1/' /var/lib/mysql/grastate.dat
   ```
3. **Arrancar el clúster en el nodo principal (`bootstrap`):**  
   En ese nodo elegido se ejecuta el comando para crear de nuevo el clúster primario:  
   ```bash
   sudo galera_new_cluster
   ```
4. **Arrancar MariaDB en los otros dos nodos:**  
   Una vez levantado el primero, se inicia el servicio de forma normal en los nodos restantes para que se unan y sincronicen automáticamente:  
   ```bash
   sudo systemctl start mariadb
   ```
## 5. Problemas encontrados y cómo se resolvieron  

1. **Conflicto de virtualización entre KVM y VirtualBox (`VERR_VMX_IN_VMX_ROOT_MODE`):**  
   * *Problema:* Al iniciar las máquinas virtuales en Linux Mint, VirtualBox fallaba porque el módulo `kvm_intel` del kernel de Linux reservaba las extensiones de virtualización por hardware.  
   * *Solución:* Se descargó temporalmente el módulo del kernel en el anfitrión con `sudo modprobe -r kvm_intel` antes de ejecutar `vagrant up`.  
2. **Fallo en la comprobación de salud de HAProxy con MariaDB 10.11 (`option mysql-check`):**  
   * *Problema:* Inicialmente se configuró `option mysql-check user haproxy_check` en HAProxy, pero MariaDB 10.11 rechazaba el paquete de comprobación de protocolo antiguo durante el *handshake*, haciendo que HAProxy marcase los tres nodos como caídos (`DOWN`) y devolviera errores de conexión.  
   * *Solución:* Se sustituyó `option mysql-check` por `option tcp-check` en `/etc/haproxy/haproxy.cfg`, verificando la disponibilidad del puerto TCP `3306` de forma limpia y repartiendo las consultas correctamente en *Round-Robin*.  
3. **Pérdida del puerto `:8080` en las redirecciones internas de WordPress:**  
   * *Problema:* Al intentar acceder a `/wp-admin`, WordPress redirigía a `http://localhost/wp-login.php` omitiendo el puerto `:8080` del mapeo de VirtualBox.  
   * *Solución:* Se accedió directamente mediante la URL completa `http://localhost:8080/wp-login.php` y se configuró el envío de la cabecera `X-Forwarded-Host $http_host` desde el balanceador Nginx hacia los servidores backend.
  
Se han omitido una cantidad, enorme de errores, de no se crea tal máquina, no tiene conexión tal máquina, y 1000 errores más, para asi no hacer tan largo el documento, y aparte que no me acuerdo de los fallos porque el documento readme lo estoy haciendo el último día, la solución, si era pequeña intentar cambiar algo, si era grande el fallo preguntar a openAI y que me ayudase con el fallo de sintaxis mayormente.  

## 6. Bibliografía  

* **Documentación oficial de Vagrant:** https://hashicorp.com  
* **Documentación oficial de MariaDB Galera Cluster:** https://mariadb.com  
* **Documentación oficial de HAProxy (TCP Load Balancing):** https://haproxy.com  
* **Documentación oficial de Nginx (Upstream y Reverse Proxy):** https://nginx.org  
* **Manual de comandos de WP-CLI:** https://wordpress.org  

### Uso de herramientas de Inteligencia Artificial  
* **Herramienta utilizada:** Gemini (Google).  
* **Fecha:** 13 de diciembre de 2026.  
* **Finalidad:** Apoyo en el diseño de la arquitectura de 4 capas en `Vagrantfile`, resolución del problema de comprobación `tcp-check` en HAProxy con MariaDB 10.11.  



### 2.3. Script del balanceador de base de datos (`provision/haproxy.sh`)

* `apt-get update -y` y `apt-get install -y haproxy` --> Estas líneas actualizan la lista de paquetes e instalan el balanceador TCP/HTTP **HAProxy**.
