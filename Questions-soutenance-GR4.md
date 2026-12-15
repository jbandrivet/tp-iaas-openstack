# Questions de soutenance, groupe GR4

Réponses préparées sur l'infrastructure réelle du groupe GR4 (région DE1), le 15/12/2026.

**S1.** Depuis votre poste, un curl vers le port 8080 de la Floating IP de web1 attend 5 secondes puis abandonne. Citez deux causes possibles. Comment les distinguez-vous, avec une commande pour chacune ?

Réponse :

Un délai dépassé veut dire que le paquet est jeté sans réponse. Un service arrêté répondrait tout de suite « Connection refused ».
– Cause 1 : le groupe de sécurité n'autorise pas le 8080 depuis notre adresse. Ça nous est arrivé : notre adresse de sortie a changé en cours de journée. Commandes : curl -s https://api.ipify.org pour notre adresse, puis openstack security group rule list GR4-LAB-sg-web --ingress pour voir si elle y est.
– Cause 2 : le pare-feu UFW dans la VM bloque le 8080 depuis Internet. Commande : ssh gr4-lab-ins-web1 sudo ufw status verbose.
Pour trancher : ssh gr4-lab-ins-web1 sudo tcpdump -ni ens3 tcp port 8080 pendant le curl. Aucun paquet : c'est le groupe de sécurité. Les paquets arrivent mais pas de réponse : c'est UFW.

**S2.** Votre volume est de type classic-luks. Qui détient la clé ? Si quelqu'un obtient un shell root sur web1, vos données sont-elles protégées ?

Réponse :

La clé est gardée par OpenStack, dans Barbican. Pas par nous, pas par la VM. Le chiffrement se fait côté infra, la VM voit un disque en clair.
Non. Avec root sur web1, l'attaquant lit le disque déjà déchiffré, comme l'application. Le chiffrement protège seulement contre le vol des disques physiques chez OVHcloud.

**S3.** Le stockage bloc de la région perd votre volume : lequel vous sauve, le snapshot de l'étape 15 ou le backup de l'étape 18 ? Les messages publiés aujourd'hui sont-ils dans ce backup ?

Réponse :

Le backup. Il est copié dans le stockage objet, hors du stockage bloc. Le snapshot est sur le même stockage que le volume : il est perdu avec lui.
Non. Le backup a été pris sur GR4-LAB-vol-data avant l'étape 17. Depuis, les données sont sur le partage NFS, et aujourd'hui les messages sont dans PostgreSQL. Les messages d'aujourd'hui ne sont pas dans ce backup.

**S4.** web2 a été créée depuis l'image de web1. Pourquoi web2 a-t-elle son propre nom d'hôte et monte-t-elle tout de suite le partage NFS ?

Réponse :

Nom d'hôte : au premier démarrage, cloud-init applique le nom de la nouvelle instance et refait les clés d'hôte SSH. Puis deploy.sh écrit ce nom dans l'environnement de Simple App.
NFS : l'image contient /etc/fstab de web1, avec la ligne du partage. Et l'accès au partage pour 10.4.10.12 a été ajouté à l'étape 20, avant la création de web2. Au démarrage, web2 monte donc le partage sans rien faire.

**S5.** Montrez-moi dans Horizon la règle SSH ajoutée à l'étape 20. Elle affiche 0.0.0.0/0 dans IP Range : pourquoi n'ouvre-t-elle pas SSH à Internet ? Par où passe votre connexion SSH vers web2 ?

Réponse :

Dans Horizon : Network > Security Groups > GR4-LAB-sg-web > Manage Rules, la ligne Ingress TCP 22 dont Remote est le groupe GR4-LAB-sg-web.
Ce n'est pas un CIDR mais un groupe distant. Elle autorise seulement les Ports qui ont le groupe GR4-LAB-sg-web, donc nos web. C'est la colonne Remote Security Group qui la limite, pas IP Range.
Chemin : le PC se connecte à web1 par sa Floating IP 57.129.111.192 sur le port 22. Puis de web1 vers 10.4.10.12 sur le port 22, avec ProxyJump. La session est chiffrée du PC jusqu'à web2.

**S6.** Sur web1, depuis quelle adresse IP arrivent les requêtes de Simple App : celle du navigateur, la Floating IP, le VIP 10.G.10.10, ou une autre ? Déduisez-en pourquoi votre règle 8080 vise 10.G.10.0/24.

Réponse :

Une autre : les adresses des amphorae du répartiteur. Chez nous 10.4.10.200 et 10.4.10.209. On les voit dans le journal de Simple App (journalctl -u simple-app). Pas l'adresse du navigateur, pas la Floating IP, pas le VIP.
Ces adresses sont prises dans le pool DHCP et peuvent changer si le répartiteur est recréé. On ouvre donc tout 10.4.10.0/24. Avec 10.4.10.10/32, les sondes seraient bloquées et les membres passeraient en ERROR.

**S7.** Racontez comment vous avez créé l'écouteur HTTP, le pool, les membres et la sonde : avec quel outil, dans quel ordre, et qui l'a fait ? Ouvrez ensuite l'onglet Members du pool dans Horizon.

Réponse :

Outil : Horizon, un seul assistant Create Listener, dans Répartiteurs de charge > GR4-LAB-lb-web > Listeners.
Ordre :
– d'abord la règle 8080 depuis 10.4.10.0/24 dans GR4-LAB-sg-web ;
– Listener Details : GR4-LAB-listener-http, HTTP, port 80 ;
– Pool Details : GR4-LAB-pool-web, ROUND_ROBIN, sans persistance ;
– Pool Members : web1 10.4.10.11 et web2 10.4.10.12, port 8080, poids 1 ;
– Monitor Details : GR4-LAB-health-web, HTTP GET /health, code 200, Delay 5, Timeout 3, Max Retries 3, Max Retries Down 3.
Les membres sont restés en ERROR au début : la règle avait été saisie en 10.4.10.0/32. Corrigée en /24, ils sont passés ONLINE en 15 secondes.
Fait par : X.
Onglet Members : Répartiteurs de charge > GR4-LAB-lb-web > Listeners > GR4-LAB-listener-http > GR4-LAB-pool-web > Members.

**S8.** Vous arrêtez Simple App sur web2. Avec vos réglages de sonde (Delay 5, Timeout 3, Max Retries Down 3), au bout de combien de temps le membre passe-t-il en ERROR ? Combien de requêtes clients échouent pendant ce temps ? Et si c'est la VM entière qui se fige ?

Réponse :

ERROR après 3 sondes ratées, une toutes les 5 s : environ 15 s, 18 s au plus.
Requêtes en échec : 0. On l'a mesuré : 21 requêtes de suite servies par web1, toutes en 200. Le service arrêté refuse la connexion tout de suite, et le répartiteur renvoie aussitôt vers web1, sans attendre la sonde.
VM figée : plus de refus, plus de réponse du tout. Les requêtes envoyées à web2 attendent jusqu'au délai et échouent, environ une sur deux, pendant les 15 à 18 s qu'il faut à la sonde pour retirer web2.

**S9.** Le répartiteur vous envoie tour à tour sur web1 et web2, sans persistance de session, et vous restez connecté. Comment est-ce possible ?

Réponse :

Les sessions et la clé qui signe les cookies sont sur le partage NFS commun, dans /var/lib/simple-app. web1 et web2 lisent les mêmes fichiers. Ils reconnaissent donc le même cookie, peu importe qui répond.

**S10.** Où se trouve votre clé privée TLS aujourd'hui ? Citez chaque endroit. Le trafic entre le répartiteur et web1 est-il chiffré ? Pourquoi le certificat est-il établi pour la Floating IP de votre répartiteur et pas pour le VIP ? Que verront vos utilisateurs 30 jours après sa création ?

Réponse :

La clé privée est :
– sur le poste, dans ~/gr4-cert, fichiers lb.key et lb.p12, en 0600 ;
– dans Barbican, secret GR4-LAB-cert-lb ;
– dans les amphorae du répartiteur, qui s'en servent pour le TLS.
Elle n'est ni sur les web, ni dans le dépôt, ni dans le compte rendu.
Non, entre le répartiteur et web1 c'est du HTTP en clair, sur le port 8080, dans le réseau privé.
Les utilisateurs se connectent à la Floating IP 57.129.72.118. Le navigateur compare le certificat à l'adresse qu'il a demandée. Le VIP 10.4.10.10 est privé, aucun client ne le voit.
Après 30 jours, le 14/01/2027, le certificat expire : le navigateur affiche une erreur de sécurité et bloque la page. Aujourd'hui il affiche déjà une alerte, parce que le certificat est signé par nous et pas par une autorité reconnue.

**S11.** Un attaquant devient root sur web1. Quels secrets y trouve-t-il, et que peut-il en faire ? Comment révoquez-vous les identifiants S3 ?

Réponse :

Secrets sur web1 :
– /etc/simple-app/s3-credentials : lire, ajouter et effacer tous les objets S3 du projet, de n'importe où ;
– /etc/simple-app/db-password et ~/pg/user-simple_app.pw : lire et modifier les messages dans PostgreSQL ;
– ~/pg/avnadmin.pw : le compte d'administration de la base, tous les droits sur la base ;
– ~/.ovh.conf : l'accès à l'API OVHcloud pour la base managée, il peut la modifier ou la supprimer ;
– sur le partage NFS : password.txt, le mot de passe commun de Simple App, et secret.key, qui permet de fabriquer de faux cookies de session ;
– il peut aussi rebondir en SSH vers web2.
Révoquer S3 : depuis le poste, openstack ec2 credentials list pour trouver la clé d'accès, puis openstack ec2 credentials delete avec cette clé. Ensuite créer une nouvelle paire, la remettre dans /etc/simple-app/s3-credentials sur les deux web et relancer deploy.sh. Changer aussi les autres secrets trouvés.

**S12.** Vous devez ajouter un troisième web derrière le répartiteur. Listez dans l'ordre tout ce qu'il faut créer ou modifier.

Réponse :

– Port GR4-LAB-port-web3 en 10.4.10.13, avec le groupe GR4-LAB-sg-web ;
– règle d'accès au partage NFS pour 10.4.10.13 en rw ;
– instance GR4-LAB-ins-web3 depuis l'image GR4-LAB-img-web1, sur ce Port, dans le server group (l'anti-affinité demande alors 3 hôtes différents) ;
– alias SSH gr4-lab-ins-web3 sur le poste, par rebond via web1 ;
– sur web3 : copier s3-credentials, db-password, db-ca.pem et ~/pg/db.env, puis relancer deploy.sh ;
– si UFW est actif sur les web, mêmes règles sur web3 ;
– membre 10.4.10.13 port 8080 dans GR4-LAB-pool-web, puis vérifier qu'il passe ONLINE.
Rien à changer dans le groupe de sécurité ni pour la base : les règles visent déjà 10.4.10.0/24.
