# Compte rendu du TP IaaS OpenStack OVHcloud

- Groupe : GR4
- Membres :
- Région : DE1
- Date du dépôt : 15/12/2026

Rappels :

- Un seul compte rendu par groupe pour tout le module : le même fichier se complète à chaque séance et se dépose sur Moodle en fin de séance.
- Répondre sous chaque question, à la place prévue. Les questions sont rangées par partie du TP. Les parties ne bloquent pas les séances : à chaque dépôt, répondre aux questions des étapes réalisées, quelle que soit leur partie.
- Aucune preuve n'est demandée : ni capture d'écran, ni sortie de commande. Le formateur contrôle l'infrastructure avec le script de diagnostic.
- Aucun secret dans ce compte rendu : ni mot de passe, ni jeton, ni clé privée, ni secret d'application credential, ni identifiants S3, ni contenu de clouds.yaml ou de .ovh.conf.

## Partie 1 : réseau privé et première VM

Étapes 1 à 11 du TP, prévues le 26/11 (repère indicatif).

Compte rendu du 26/11 déjà déposé sur l'ancien sujet, avec sa propre numérotation : ne pas répondre à Q1 à Q15 ci-dessous, sauf pour traiter un point resté sans réponse dans ce dépôt.

**Q1.** Dans la vue détaillée du réseau, relever son type et son VLAN ID (provider:segmentation_id). Qui l'a choisi ? Que changerait un VLAN ID identique pour deux réseaux d'un même vRack ?

Réponse :

Type vrack, VLAN ID 2800.
Ce n'est pas nous qui l'avons choisi : OpenStack et OVHcloud l'ont attribué tout seuls à la création du réseau dans Horizon.
Deux réseaux du même vRack avec le même VLAN ID seraient le même réseau : les machines des deux réseaux se verraient, avec des risques de conflits d'adresses.

**Q2.** Combien d'adresses contient 10.4.10.0/24 et combien sont utilisables par des VM ? Quelles adresses sont réservées, et par quoi ?

Réponse :

256 adresses. 254 adresses de machines, sans 10.4.10.0 (réseau) et 10.4.10.255 (diffusion).
Réservées : 10.4.10.1 pour la Gateway, 10.4.10.100 et 10.4.10.101 pour les serveurs DHCP. Il reste 251 adresses pour des VM.
Le pool DHCP va de 10.4.10.100 à 10.4.10.220. Nos adresses fixes (.10, .11, .12) sont hors du pool.

**Q3.** À quoi sert la Gateway ? Sans elle, que peut faire une VM qui n'a qu'une adresse 10.4.10.x ?

Réponse :

La Gateway relie le réseau privé à Internet. Elle donne la sortie Internet (SNAT) et permet d'associer des Floating IP.
Sans elle, une VM en 10.4.10.x ne parle qu'aux machines du même réseau privé. Pas d'Internet, pas de mises à jour, et elle n'est pas joignable depuis l'extérieur.

**Q4.** Pourquoi le port 22 n'est-il pas ouvert à 0.0.0.0/0 alors que le port 80 l'est ?

Réponse :

Le port 80 c'est le site web : il doit être ouvert à tout le monde.
Le port 22 c'est l'administration : nous seuls en avons besoin. Ouvert à 0.0.0.0/0, tous les robots d'Internet viendraient essayer des mots de passe ou des failles SSH. On le limite à notre adresse d'administration.

**Q5.** Un groupe de sécurité est-il stateful ? Que se passe-t-il pour les réponses aux connexions entrantes autorisées ?

Réponse :

Oui, il est stateful. Il suit les connexions.
Quand une connexion entrante est autorisée, les réponses repartent toutes seules, sans règle de sortie à écrire. Pareil dans l'autre sens pour les connexions sortantes.

**Q6.** Que garantit la politique anti-affinity ? Une VM déjà créée peut-elle être ajoutée au server group après coup ? Pourquoi web1 doit-elle y entrer dès sa création, alors qu'elle restera seule jusqu'à l'étape 21 ?

Réponse :

anti-affinity garantit que les VM du groupe sont sur des hyperviseurs différents. Une panne d'hôte n'arrête pas tout.
Non, une VM déjà créée ne peut pas entrer dans le server group après coup. Le groupe se choisit seulement à la création.
web1 doit donc y être dès le début. Sinon, à l'étape 21, web2 ne pourrait pas être placée loin de web1.

**Q7.** Pourquoi créer un Port avec une adresse fixe plutôt que laisser le DHCP attribuer l'adresse de web1 ? Que deviendrait le membre du Load Balancer de l'étape 23, qui vise 10.4.10.11, si l'adresse changeait à la recréation de la VM ?

Réponse :

Avec un Port à adresse fixe, web1 garde toujours 10.4.10.11, même si on recrée la VM. Avec le DHCP, l'adresse peut changer.
Le membre du Load Balancer vise 10.4.10.11. Si l'adresse changeait, le membre viserait une adresse vide : il passerait en ERROR et web1 ne recevrait plus de trafic. Pareil pour l'accès au partage NFS, donné par adresse.

**Q8.** Avantages et inconvénients d'un disque racine local face à un volume racine Cinder ? Donner un cas où chaque choix est le bon.

Réponse :

Disque local : rapide, compris dans le prix du flavor, mais il disparaît avec la VM et ne se déplace pas.
Volume Cinder : il survit à la VM, se détache, se rattache, se sauvegarde par snapshot ou backup. Mais il est payé en plus et passe par le réseau.
– disque local : des web qu'on recrée à volonté depuis une image, sans données dedans ;
– volume : une machine dont le disque doit survivre, ou qu'on veut pouvoir agrandir ou sauvegarder.
Chez nous web1 démarre sur un volume de 50 Go par erreur, au lieu du disque local demandé.

**Q9.** L'interface réseau de la VM porte-t-elle la Floating IP ? Où se fait la correspondance entre ${FIP} et 10.4.10.11 ?

Réponse :

Non. Dans web1, l'interface ens3 n'a que 10.4.10.11. La Floating IP n'y est pas.
La correspondance entre 57.129.111.192 et 10.4.10.11 se fait dans le routeur Neutron, la Gateway, par traduction d'adresse (DNAT à l'entrée, SNAT à la sortie).

**Q10.** Quelle adresse source voit api.ipify.org ? Distinguer SNAT, DNAT et Floating IP. Que deviendrait la sortie Internet si la Floating IP était dissociée mais la Gateway conservée ?

Réponse :

Depuis web1, api.ipify.org voit 57.129.111.192 : sa Floating IP.
– SNAT : la Gateway remplace l'adresse privée source par son adresse publique pour sortir. Plusieurs VM partagent cette adresse.
– DNAT : la Gateway remplace l'adresse publique de destination par l'adresse privée, pour entrer.
– Floating IP : une adresse publique pour une seule VM, dans les deux sens (DNAT et SNAT).
Sans Floating IP, avec la Gateway, web1 sortirait encore sur Internet par le SNAT de la Gateway, avec son adresse 135.125.185.205. C'est ce que voit web2, qui n'a pas de Floating IP. Mais web1 ne serait plus joignable depuis Internet.

**Q11.** Dans Horizon (Network > Routers), puis avec openstack router show et openstack port list --router, quelle ressource Neutron porte la Gateway créée à l'étape 1 ? Quelles sont ses interfaces, avec leur réseau et leur adresse, et à quoi sert chacune ?

Réponse :

La Gateway est un routeur Neutron : GR4-LAB-gw-internet.
– 135.125.185.205 sur Ext-Net : la passerelle externe, la sortie vers Internet ;
– 10.4.10.1 sur GR4-LAB-sub-web : la passerelle du sous-réseau, donnée aux VM par le DHCP ;
– 10.4.10.153 sur GR4-LAB-sub-web : le port SNAT centralisé, qui fait sortir les VM sans Floating IP.

**Q12.** Différence entre authentification et autorisation dans Keystone. Qu'est-ce qu'un jeton ? Pourquoi expire-t-il, et pourquoi sa valeur ne doit-elle jamais figurer dans un rendu ?

Réponse :

Authentification : Keystone vérifie qui on est, avec l'utilisateur et le mot de passe.
Autorisation : Keystone dit ce qu'on a le droit de faire, selon le projet et les rôles.
Le jeton est une preuve d'identité temporaire, envoyée avec chaque appel à la place du mot de passe.
Il expire pour limiter les dégâts s'il est volé. Il ne doit jamais être dans un rendu : tant qu'il est valable, celui qui le lit a tous nos droits sur le projet.

**Q13.** (Question à répondre uniquement si vous avez créé un application credential, à l'étape 9 ou en approfondissement.) Sans --role, quels rôles reçoit l'application credential ? Que reste-t-il de traçable si tous les membres partagent le mot de passe du groupe ? Pourquoi une expiration en fin de séance ?

Réponse :

NON. Nous n'avons pas créé d'application credential.

**Q14.** Pourquoi le fichier s'appelle-t-il 01-hardening.conf et non 99-hardening.conf ? Quel fichier d'origine contient une valeur contraire et comment le retrouver ? Que fait sshd -t avant le reload ?

Réponse :

sshd garde la première valeur lue pour chaque option. Ubuntu 24.04 lit les fichiers de /etc/ssh/sshd_config.d/ en tête de sshd_config, par ordre alphabétique. 01-hardening.conf passe avant les autres, donc nos valeurs gagnent. Un 99-hardening.conf passerait après 60-cloudimg-settings.conf et ne serait pas toujours pris.
Valeur contraire : /etc/ssh/sshd_config contient X11Forwarding yes. On le retrouve avec grep -rn X11Forwarding /etc/ssh/, et sshd -T montre la valeur réellement appliquée.
sshd -t vérifie la syntaxe de la configuration avant le reload. Si elle est fausse, on ne recharge pas, et on ne se coupe pas l'accès SSH.

**Q15.** Que facture encore OVHcloud pour une instance en shelve, pour une instance arrêtée (SHUTOFF), et pour la Floating IP et la Gateway conservées ? Pourquoi la Floating IP reste-t-elle la même au retour ?

Réponse :

En shelve : le calcul n'est plus facturé. Reste facturée l'image ou le volume qui garde le disque.
Arrêtée en SHUTOFF : l'instance reste réservée sur l'hyperviseur, elle est facturée comme allumée.
La Floating IP et la Gateway restent facturées tant qu'elles existent, environ 2 € par mois chacune.
La Floating IP reste la même parce qu'elle est associée au Port Neutron de web1, pas à l'hyperviseur. Le shelve garde le Port, l'unshelve rebranche la VM dessus.

## Partie 2 : Simple App, stockage et seconde VM

Étapes 12 à 21 du TP, prévues le 14/12 (repère indicatif).

**Q16.** Après un unshelve (étape 11 ou début de séance), quels éléments sont identiques à ceux d'avant le shelve (adresse privée, Floating IP, disque, nom d'hôte, clé d'hôte SSH) et lequel peut avoir changé ? Pourquoi le Port Neutron GR4-LAB-port-web1 et la Floating IP restent-ils les mêmes alors que la VM a quitté l'hyperviseur ?

Réponse :

Restent pareils : l'adresse privée 10.4.10.11, la Floating IP, le disque, le nom d'hôte et la clé d'hôte SSH. Pas d'alerte SSH à la reconnexion.
Peut changer : l'hyperviseur. Chez nous il a changé, hostId 2a6c8d3b… avant le shelve, 5f600517… après.
Le Port et la Floating IP appartiennent à Neutron, pas à l'hyperviseur. Le shelve libère l'hyperviseur mais garde l'instance et ses Ports. À l'unshelve, la VM revient sur le même Port. Même adresse, même Floating IP.

**Q17.** Avant la règle 8080, le curl attend jusqu'au délai maximal au lieu d'échouer aussitôt. Quelle couche jette le paquet ? Qu'aurait-on observé si la règle existait mais que le service n'écoutait que sur 127.0.0.1 ?

Réponse :

C'est le groupe de sécurité qui jette le paquet. Il ne répond rien, donc curl attend jusqu'au délai maximal.
Si la règle existait et que le service écoutait seulement sur 127.0.0.1, le paquet arriverait sur la VM. La VM refuserait tout de suite la connexion : Connection refused, sans attente.

**Q18.** Où sont stockés les messages et les images ? Que deviennent-ils si web1 est supprimée ?

Réponse :

Dans /var/lib/simple-app : messages, images, identifiants et sessions.
Au début sur le disque de web1. Depuis l'étape 17 sur le partage NFS GR4-LAB-share-app.
Si web1 est supprimée :
– sur le disque local, tout est perdu avec la VM ;
– sur le partage NFS, les données restent et web2 continue à les servir.

**Q19.** Avec le type classic-luks, qui détient la clé de chiffrement, et contre quelle menace ce chiffrement protège-t-il ? Protège-t-il encore les données si la VM est compromise ?

Réponse :

La clé est gardée par OpenStack, dans Barbican. Pas par nous, pas par la VM. Le chiffrement se fait côté infra, la VM voit un disque en clair.
Il protège contre le vol ou la récupération des disques physiques chez OVHcloud.
Si la VM est piratée, il ne protège plus rien. Le pirate lit le disque déjà déchiffré, comme l'application.

**Q20.** Comparer le disque local du flavor et le volume : que devient chacun si web1 est supprimée, et lequel peut être rattaché à une autre VM ?

Réponse :

– Disque local du flavor : supprimé avec la VM, ne se rattache pas ailleurs.
– Volume GR4-LAB-vol-data : reste après la suppression de la VM, se détache et se rattache à une autre VM.
Chez nous, web1 et web2 démarrent sur un volume de 50 Go qui n'est pas supprimé avec la VM. Leur disque système resterait aussi.

**Q21.** Un snapshot pris sur un volume attaché et en écriture est-il cohérent pour l'application ? Que faudrait-il faire avant pour qu'il le soit ? Pourquoi un snapshot ne remplace-t-il pas une sauvegarde ?

Réponse :

Non. Le snapshot fige le disque comme une coupure de courant. Les écritures encore en mémoire ne sont pas dedans, un fichier peut être à moitié écrit.
Pour qu'il soit cohérent : arrêter Simple App ou geler le système de fichiers (fsfreeze), prendre le snapshot, relancer.
Ce n'est pas une sauvegarde : il est sur le même stockage que le volume et dépend de lui. Si le stockage bloc est perdu, le snapshot aussi.

**Q22.** Pourquoi le share network doit-il viser le sous-réseau des web plutôt qu'un réseau séparé ? Quelle adresse du plan d'adressage le serveur de partage va-t-il occuper ?

Réponse :

Les web doivent joindre le serveur de partage directement, sans routeur. Il faut donc le mettre dans leur sous-réseau GR4-LAB-sub-web. Sur un autre réseau, les web ne le verraient pas.
Il prend une adresse du pool DHCP du sous-réseau web. Chez nous 10.4.10.143.

**Q23.** L'accès au partage est accordé par adresse IP. Qu'impliquerait une règle d'accès 0.0.0.0/0 ? Pourquoi les adresses fixes des web sont-elles ici indispensables ?

Réponse :

Avec 0.0.0.0/0, toute machine qui joint le serveur de partage pourrait lire et écrire dedans, sans mot de passe. N'importe quelle VM pourrait lire ou effacer les données.
L'accès se donne par adresse IP. Les web ont des adresses fixes, 10.4.10.11 et 10.4.10.12. La règle reste juste même si on recrée la VM. Avec le DHCP l'adresse pourrait changer : le web perdrait l'accès, ou une autre machine le gagnerait.

**Q24.** Pourquoi ne pas attacher le même volume ext4 aux deux web plutôt que d'utiliser NFS ?

Réponse :

Un volume ext4 n'est pas fait pour deux machines en même temps. Chacune garde son cache et écrit sans prévenir l'autre. Le système de fichiers est vite cassé.
Avec NFS, un seul serveur gère les fichiers. Les deux web lisent et écrivent les mêmes fichiers sans problème.

**Q25.** Comparer le snapshot de l'étape 15 et le backup : emplacement, dépendance au volume d'origine, usage. Lequel protège contre la perte du stockage bloc ?

Réponse :

– Snapshot, étape 15 : sur le même stockage que le volume, lié à lui, rapide. Sert à revenir en arrière ou à copier un volume.
– Backup, étape 18 : copié dans le stockage objet, hors du stockage bloc, ne dépend plus du volume. Sert à restaurer après une vraie perte.
C'est le backup qui protège contre la perte du stockage bloc.

**Q26.** Les messages publiés après l'étape 17 sont-ils dans ce backup ? Que faudrait-il sauvegarder pour protéger les données actuelles de Simple App ?

Réponse :

Non. Le backup a été pris sur GR4-LAB-vol-data. Depuis l'étape 17 les données sont sur le partage NFS. La restauration ne montre que les messages d'avant l'étape 17.
Il faut sauvegarder le partage NFS GR4-LAB-share-app : snapshot du partage, ou copie régulière de /var/lib/simple-app vers le stockage objet.

**Q27.** Qu'est-ce que web2 héritera de web1 par cette image, et qu'est-ce qui sera propre à web2 ? Pourquoi ne faut-il pas créer l'image tant que /etc/fstab référence encore le volume GR4-LAB-vol-data ?

Réponse :

web2 récupère le disque système de web1 : Ubuntu et ses mises à jour, le durcissement SSH, fail2ban, /opt/simple-app, config.sh, le service systemd et /etc/fstab avec le montage NFS.
Propre à web2 : son nom d'hôte, ses clés d'hôte SSH refaites par cloud-init, son Port 10.4.10.12, son hyperviseur. Pas de Floating IP, pas de volume attaché.
Si /etc/fstab citait encore GR4-LAB-vol-data, web2 chercherait au démarrage un volume qu'elle n'a pas. Il n'est attaché qu'à une seule VM. Grâce à nofail elle resterait joignable, mais Simple App ne démarrerait pas sans ses données.
web1 démarre sur un volume, donc l'image GR4-LAB-img-web1 fait 0 octet. Elle pointe vers un snapshot de volume de 50 Go.

**Q28.** Pourquoi la règle SSH interne vise-t-elle le groupe GR4-LAB-sg-web plutôt que le CIDR 10.4.10.0/24 ? Quelles machines du sous-réseau seraient autorisées avec le CIDR et ne le sont pas avec le groupe ?

Réponse :

La règle par groupe autorise seulement les Ports qui ont GR4-LAB-sg-web, donc nos web, quelle que soit leur adresse. Elle suit toute seule l'ajout ou le retrait d'un web.
Avec le CIDR 10.4.10.0/24, seraient aussi autorisés : le serveur de partage NFS, les amphorae du répartiteur, et toute autre machine mise dans ce sous-réseau.

**Q29.** Que se serait-il passé à la création de web2 si un seul hôte avait été disponible ? Pourquoi l'anti-affinité est-elle nécessaire pour que deux web améliorent la disponibilité ?

Réponse :

Avec un seul hôte, l'anti-affinité aurait refusé de mettre web2 à côté de web1. La création aurait fini en ERROR.
Sans anti-affinité, les deux web peuvent tomber sur le même hôte. Une panne de cet hôte arrête les deux d'un coup. Chez nous les hostId sont différents, 5f600517… et ea545d67….

**Q30.** Par quel chemin web2 télécharge-t-elle ses mises à jour, et par quel chemin s'y connecte-t-on en SSH ? Pourquoi web1 ne voit-elle pas le contenu de la session SSH vers web2 ?

Réponse :

Mises à jour : web2 sort sur Internet par la Gateway GR4-LAB-gw-internet, sans Floating IP.
SSH : du PC vers web1 par sa Floating IP, puis de web1 vers 10.4.10.12 avec ProxyJump, grâce à la règle SSH du groupe.
web1 ne voit pas le contenu. La session SSH est chiffrée du PC jusqu'à web2. web1 ne fait que passer le flux chiffré.

## Partie 3 : Load Balancer, HTTPS, S3 et base managée

Étapes 22 à 30 du TP, prévues le 15/12 (repère indicatif).

**Q31.** Distinguer le VIP, la Floating IP qui sera associée au répartiteur et les adresses des amphorae. Pourquoi la Gateway du réseau privé est-elle nécessaire pour publier un répartiteur placé sur un réseau privé ?

Réponse :

– VIP 10.4.10.10 : adresse privée du répartiteur dans le sous-réseau web. Les amphorae se la partagent.
– Floating IP 57.129.72.118 : adresse publique, renvoyée vers le VIP.
– Adresses des amphorae : prises dans le pool DHCP du sous-réseau. C'est d'elles que partent les requêtes vers les web.
La Floating IP est portée par le routeur. Sans Gateway, pas de lien entre Internet et le réseau privé : pas de renvoi vers le VIP, pas de retour des réponses.

**Q32.** Pourquoi la règle 8080 vise-t-elle 10.4.10.0/24 plutôt que le VIP 10.4.10.10/32 ? Que verrait-on dans member list sans cette règle ?

Réponse :

Les requêtes et les sondes n'arrivent pas depuis le VIP mais depuis les amphorae, qui sont dans le pool DHCP. Il faut donc ouvrir tout 10.4.10.0/24.
Sans cette règle, les deux membres sont en ERROR dans member list. On l'a vu : la règle avait été mise en 10.4.10.0/32, les membres sont passés ONLINE dès qu'elle a été remise en /24.

**Q33.** Avec Delay 5, Timeout 3, Max Retries 3 et Max Retries Down 3, combien de temps faut-il au plus pour retirer un membre en panne, puis pour le réintégrer après sa réparation ? Quel est l'inconvénient d'une sonde plus rapide ?

Réponse :

Retrait : 3 sondes ratées, une toutes les 5 s, chacune peut attendre 3 s. Environ 15 à 18 s au plus.
Retour : 3 sondes réussies. Environ 15 s.
Une sonde plus rapide charge plus les web. Elle retire aussi un web juste lent, qui sort et rentre sans arrêt.

**Q34.** Pourquoi la session reste-t-elle ouverte alors que le répartiteur alterne sans affinité de session ? Quelle autre solution existe (persistance par adresse source ou par cookie), et quelle limite a-t-elle quand un web tombe ?

Réponse :

Les sessions et la clé des cookies sont sur le partage NFS commun. web1 et web2 reconnaissent le même cookie, peu importe qui répond.
Autre solution : la persistance de session, par adresse source ou par cookie. Le client va toujours sur le même web.
Limite : si ce web tombe, le client part sur l'autre qui ne connaît pas sa session. Il est déconnecté. Et la charge est mal répartie si beaucoup de clients sortent par la même adresse.

**Q35.** Pendant la panne de web2, combien de requêtes ont échoué et pendant combien de temps ? Comparer avec le calcul de Q33. Quelle réponse le client reçoit-il quand aucun membre n'est ONLINE ?

Réponse :

0 requête en échec. web1 et web2 alternent jusqu'à 12:25:07. À partir de 12:25:09 seul web1 répond, toujours en 200, jusqu'à la fin de l'essai à 12:25:31. 21 requêtes de suite sur web1. Aucune coupure pour le client.
Q33 donnait 15 à 18 s avant le retrait de web2 par la sonde. Pourtant rien n'a échoué : le service arrêté refuse la connexion tout de suite, et le répartiteur envoie aussitôt la requête sur web1, sans attendre la sonde.
Aucun membre ONLINE : le répartiteur répond lui-même, code 503, « 503 Service Unavailable - No server is available to handle this request. ».

**Q36.** Où le TLS est-il terminé, et quel tronçon reste en clair ? Dans quel cas faudrait-il chiffrer aussi le trafic entre le répartiteur et les web ?

Réponse :

Le TLS est terminé sur le répartiteur, écouteur GR4-LAB-listener-https sur 443. Le navigateur parle en HTTPS jusqu'au VIP.
Entre le répartiteur et les web, ça reste en HTTP, en clair, sur le port 8080 dans le réseau privé.
Il faudrait chiffrer ce tronçon si le réseau privé n'est pas sûr, partagé avec d'autres machines ou d'autres équipes, ou si la loi l'impose : santé, paiement, données personnelles sensibles.

**Q37.** Pourquoi passer par Barbican plutôt que de donner le certificat et la clé directement au répartiteur ? Que se passe-t-il pour les clients dans 30 jours, et que faut-il faire pour l'éviter ?

Réponse :

Barbican garde la clé privée chiffrée, à un seul endroit, avec des droits d'accès. L'écouteur n'a que la référence du secret. La clé n'est ni dans sa configuration ni dans les commandes. On peut changer le certificat sans refaire l'écouteur.
Dans 30 jours, le 14/01/2027, le certificat expire. Les navigateurs affichent une erreur et curl échoue.
Pour l'éviter : refaire un certificat avant la date, le mettre dans un nouveau secret Barbican, puis sur l'écouteur. Le mieux : un vrai certificat, par exemple Let's Encrypt, avec un nom de domaine et un renouvellement automatique.

**Q38.** Pourquoi déplacer les images du partage NFS vers S3 ? Par quel chemin réseau l'image arrive-t-elle dans le navigateur, et qu'est-ce que cela change pour la charge des web et du répartiteur ?

Réponse :

Le partage NFS est un point unique de panne et il passe par les web. S3 est fait pour stocker beaucoup de fichiers, il est redondant chez OVHcloud et se paie à l'usage.
Chemin de l'image : le navigateur la télécharge directement sur s3.de.io.cloud.ovh.net, avec une URL signée valable une heure. Elle ne passe ni par le répartiteur ni par les web.
Les web et le répartiteur ne transportent plus que les pages. Moins de charge et moins de trafic pour eux, surtout avec beaucoup d'images.

**Q39.** Pourquoi un seul membre crée-t-il les identifiants S3, et à qui sont-ils rattachés ? Que pourrait faire une personne qui les récupère, et comment les révoquer ?

Réponse :

Un seul membre les crée pour n'avoir qu'une paire de clés à gérer et à révoquer. Chaque création en ajoute une nouvelle, sans date d'expiration.
Ils sont rattachés à l'utilisateur OpenStack du groupe et au projet. Pas à une personne, pas à une VM.
Celui qui les récupère peut lire, ajouter et effacer tous les objets du projet en S3, de n'importe où sur Internet, sans limite de temps.
Pour les révoquer : openstack ec2 credentials delete avec la clé d'accès, puis en créer une nouvelle paire et la remettre sur les web.

**Q40.** Qu'est-ce qui reste à la charge du groupe avec une base managée, par rapport à un PostgreSQL installé sur une VM ? Pourquoi la placer dans le réseau privé, et quelles adresses précises suffiraient dans --ip-restrictions ?

Réponse :

Avec une base managée, OVHcloud gère le système, les mises à jour, les sauvegardes et la surveillance. Il nous reste : les bases, les utilisateurs, les droits, les mots de passe et les adresses autorisées. Avec un PostgreSQL sur une VM, tout serait à nous.
Dans le réseau privé, la base n'a pas d'adresse publique. Elle n'est joignable que par nos machines, jamais depuis Internet.
Seuls les web parlent à la base. 10.4.10.11/32 et 10.4.10.12/32 suffiraient dans --ip-restrictions.

**Q41.** Que protège sslmode=verify-full que sslmode=require ne protège pas ? Pourquoi l'application utilise-t-elle simple_app plutôt que avnadmin ?

Réponse :

require chiffre la connexion mais ne vérifie pas qui est en face. Un faux serveur placé sur le chemin pourrait se faire passer pour la base et récupérer le mot de passe.
verify-full vérifie en plus que le certificat est signé par l'autorité de notre base (db-ca.pem) et qu'il porte bien le nom de la base. Il faut donc se connecter par le nom DNS, pas par l'adresse IP.
L'application utilise simple_app pour n'avoir que les droits utiles : sa base et sa table. avnadmin est le compte d'administration de toute la base. Si le mot de passe de l'application fuit, le pirate n'a pas les droits d'administration.

**Q42.** Que vérifie maintenant /health, et que devient le service si la base tombe ? Quels sont les avantages et les risques d'une sonde qui dépend de la base, par rapport à une sonde qui répond toujours 200 ?

Réponse :

/health lit les messages dans la base. Il répond 200 seulement si PostgreSQL répond. Sinon il renvoie 503 « Stockage temporairement indisponible ».
Si la base tombe, /health échoue sur les deux web en même temps. La sonde retire les deux membres et le répartiteur répond 503 à tout le monde.
– Avantage : un web qui ne peut plus lire les messages sort du pool. Le client ne reçoit pas une page cassée, et la panne se voit tout de suite dans member list.
– Risque : une panne de la base, même courte, coupe tout le site, y compris ce qui fonctionnerait sans elle. Une sonde toujours à 200 garde les web dans le pool même quand ils ne fonctionnent plus vraiment.

## Partie 4 : audit, cartographie et coût

Étapes 31 à 33 du TP, prévues le 17/12 (repère indicatif).

**Q43.** Lister ce qui reste joignable depuis Internet, avec la source autorisée et la raison de chaque exposition. Quelle exposition supprimer en premier en production, et par quoi la remplacer ?

Réponse :

Joignable depuis Internet :
– Floating IP du répartiteur, ports 80 et 443, depuis tout Internet : c'est le site, il doit être public.
– Floating IP de web1, port 22, depuis notre adresse d'administration : pour administrer les web.
– Floating IP de web1, port 8080, depuis notre adresse d'administration : tester Simple App sans passer par le répartiteur.
– Bucket S3 : privé, les images ne se lisent que par URL signée valable une heure.
Il y avait en plus des règles laissées par un Wi-Fi à plusieurs adresses de sortie : port 22 depuis 0.0.0.0/0, et 22 et 8080 depuis d'anciennes adresses. Elles ont été retirées le 15/12 : il reste les 4 règles attendues.
En production, à supprimer en premier : le SSH ouvert sur la Floating IP de web1, surtout depuis 0.0.0.0/0. À remplacer par un bastion ou un VPN, ou par la console Horizon, sans port 22 public. Le 8080 public est aussi à fermer : tout passe par le répartiteur.

**Q44.** Dans quel ordre faudrait-il supprimer toute l'infrastructure du groupe ? Justifier trois contraintes de cet ordre par une dépendance précise.

Réponse :

Ordre de suppression, l'inverse de la création :
– base managée, bucket S3 (vider d'abord), secret du certificat ;
– Floating IP du répartiteur, écouteurs, pool, sonde et membres, puis répartiteur ;
– web2 puis web1, puis leurs volumes de démarrage, leurs Ports, la Floating IP de web1 ;
– partage NFS puis share network, backup, snapshots puis volume GR4-LAB-vol-data, image ;
– server group, groupe de sécurité, paire de clés ;
– interface de la Gateway sur le sous-réseau, Gateway, sous-réseau, réseau.
Trois contraintes :
– un volume ne se supprime pas tant qu'il a des snapshots : GR4-LAB-snap-data avant GR4-LAB-vol-data ;
– un sous-réseau ne se supprime pas tant qu'il porte des Ports : instances, répartiteur, serveur NFS, base et interface du routeur d'abord ;
– le groupe de sécurité ne se supprime pas tant qu'un Port l'utilise : les Ports des web d'abord. Pareil pour le pool, qui ne part qu'après les écouteurs qui l'utilisent.

**Q45.** Quel est le coût mensuel estimé, et quels sont les trois postes les plus chers ? Que coûte la même infrastructure en shelve, et que proposer pour réduire le coût d'un environnement de test ?

Réponse :

Prix du catalogue public OVHcloud du 15/12/2026, hors taxes, 730 heures par mois, ce qui existe vraiment dans notre projet :
– 2 instances b3-8 : 74,75 €
– base PostgreSQL essential db1-4 : 54,46 €
– partage NFS 150 Go : 21,24 €
– répartiteur small : 6,00 €
– volumes de démarrage 2 x 50 Go : 4,31 €
– 2 Floating IP : 3,94 €
– snapshots de volume 60 Go : 2,58 €
– Gateway S : 2,00 €
– volumes chiffrés 2 x 10 Go : 0,86 €
– backup 10 Go : 0,11 €
– bucket S3 et image : moins de 0,01 €
Total : environ 170 € HT par mois.
Les trois postes les plus chers : les instances (75 €), la base managée (54 €) et le partage NFS (21 €).
En shelve, seul le calcul des instances s'arrête : environ 96 € HT par mois. Volumes, snapshots, Floating IP, Gateway, répartiteur, partage et base restent facturés. Le répartiteur et la base ne se mettent pas en shelve.
Pour réduire le coût d'un environnement de test :
– tout supprimer après la séance et tout recréer par script (Terraform ou commandes CLI) ;
– démarrer les web sur le disque local et pas sur un volume de 50 Go ;
– un partage NFS plus petit, une base plus petite ou partagée ;
– supprimer ce qui ne sert plus : le volume GR4-LAB-snap-data et les vieux snapshots.

### Pièces jointes

À joindre au compte rendu une fois la partie 4 terminée :

- [ ] Cartographie GR4-LAB-cartographie.md (étape 32) : schéma Mermaid complété des flux que l'API ne montre pas, et inventaire avec le bucket et la base managée, sans aucun secret.

## Approfondissements réalisés

Un paragraphe par approfondissement présenté à la soutenance : titre de sa section dans le TP, membres qui l'ont réalisé, ce qui a été démontré.

UFW en plus du groupe de sécurité. Réalisé par : X.
UFW activé sur web2 puis sur web1, une session SSH de secours ouverte : entrée refusée par défaut, 22 depuis notre adresse d'administration, 22 et 8080 depuis 10.4.10.0/24. Les deux membres sont restés ONLINE, le site répond en HTTP et en HTTPS, le SSH et le rebond vers web2 fonctionnent.
Démontré : un curl direct sur le 8080 de la Floating IP de web1 échoue (code 000), alors que le groupe de sécurité l'autorise encore. Le journal de web1 montre les lignes UFW BLOCK sur le port 8080.
Ordre de traversée : le groupe de sécurité d'abord, à l'entrée du Port Neutron, puis UFW dans la VM. Il faut passer les deux.
– Le groupe de sécurité protège même si la VM est piratée ou mal configurée : on le gère depuis OpenStack, pas depuis la VM.
– UFW protège ce que le groupe de sécurité laisse passer : ici le 8080 direct depuis Internet. Il filtre aussi entre machines qui ont le même groupe de sécurité.
– Limite d'UFW : root sur la VM peut le désactiver.

Diagnostic réseau avec tcpdump. Réalisé par : X.
– Capture 1, sur web1, tcpdump sur le port 8080 : les sondes arrivent de 10.4.10.200 et 10.4.10.209, les deux amphorae du répartiteur. Pas du VIP 10.4.10.10, pas du navigateur. Une vague toutes les 5 s, le Delay de la sonde. Chaque amphore ouvre 2 connexions par vague, une par écouteur (HTTP et HTTPS) qui partagent le même pool.
– Capture 2 : règle 8080 depuis 10.4.10.0/24 retirée du groupe de sécurité. 0 paquet capturé sur web1 en 20 s, les deux membres en ERROR, le site répond 503. La règle remise, les membres repassent ONLINE. C'est le groupe de sécurité qui bloque : le paquet n'arrive même pas sur la carte réseau de la VM. UFW n'y est pour rien.
– Capture 3, sur les deux web pendant la publication d'un message, ports 2049 (NFS, serveur 10.4.10.143) et 20184 (PostgreSQL, base en 10.4.10.208) : environ 1 000 paquets vers PostgreSQL par web, et seulement 14 à 19 vers NFS. Le message part dans PostgreSQL. NFS ne sert plus qu'aux sessions. La plus grosse part du trafic PostgreSQL vient des sondes : /health lit les messages dans la base à chaque sonde.
Couche responsable de chaque comportement : groupe de sécurité pour le blocage du 8080 (capture 2), répartiteur et ses amphorae pour l'origine des requêtes (capture 1), application pour le choix du stockage (capture 3).

Supervision du service. Réalisé par : X.
Script superviser.sh lancé depuis le poste, toutes les 5 s : il teste https://57.129.72.118/health à travers le répartiteur, relève l'état des membres avec openstack loadbalancer member list, et écrit une ligne OK ou ALERTE avec l'heure dans supervision.log. Une notification s'affiche sur le bureau quand l'état change.
Essai : Simple App arrêtée sur web2 à 16:25:42.
– 16:25:57 : ALERTE, web2 ERROR, 15 s après l'arrêt, comme prévu par la sonde (3 échecs à 5 s d'écart).
– 16:26:11 : Simple App relancée.
– 16:26:34 : retour à OK, web2 ONLINE, 23 s après la relance (3 sondes réussies plus l'intervalle du script).
Pendant toute la panne, /health par le répartiteur est resté à 200 : web1 répondait seul et le client ne voyait rien. Seul l'état des membres a montré la panne. Une supervision qui ne teste que l'adresse publique ne voit pas qu'un web est tombé : il faut regarder aussi les membres, ou tester chaque web.

Redimensionnement à chaud derrière le répartiteur. Réalisé par : X.
Boucle d'observation de l'étape 24 lancée, puis web2 passée de b3-8 (2 vCPU, 8 Go) à b3-16 (4 vCPU, 16 Go), puis remise en b3-8. Possible dans les deux sens parce que web2 démarre sur un volume : le disque ne change pas avec le flavor.
Agrandissement :
– 16:31:56 : lancement ;
– 16:32:20 : dernière réponse de web2 ;
– 16:32:25 à 16:32:41 : 6 requêtes en échec (000) sur 236, une sur deux. web2 est coupée net mais pas encore retirée par la sonde : ses requêtes attendent jusqu'au délai ;
– vers 16:32:58 : web2 en ERROR, tout part sur web1, plus aucune erreur ;
– 16:32:51 : web2 redémarre sur un autre hôte, toujours différent de celui de web1 (anti-affinité respectée) ;
– 16:34:00 : web2 répond de nouveau. Indisponibilité de web2 : 1 min 40.
OVHcloud a confirmé le redimensionnement tout seul (confirmResize à 16:33:23) : pas besoin de openstack server resize confirm.
Vérifié sur web2 : 4 processeurs, 15 Go, Simple App, NFS et UFW revenus seuls. deploy.sh relancé : base prête, contrôle local réussi.
Retour en b3-8 : lancé à 16:37:33, VM redémarrée à 16:38:37, confirmé à 16:39:27, web2 ONLINE avec 2 processeurs. La boucle était arrêtée pendant ce retour : erreurs non comptées.
Ce que le répartiteur apporte : le site reste en ligne pendant toute l'opération, web1 sert seul. Sans lui, 1 min 40 de coupure totale. Limite : les quelques secondes avant que la sonde retire web2. Pour zéro erreur, il faudrait d'abord retirer web2 du pool (poids 0 ou membre désactivé), attendre, redimensionner, puis la remettre.

Tests de cloisonnement. Réalisé par : X.
Tests en lecture seule depuis le poste, avec nc -vz -w 5, curl et tcpdump (script cloisonnement/tests.sh). Références d'abord : SSH du poste vers web1, base et partage NFS depuis web1 : tout réussit.
– 1. SSH vers web1 depuis une adresse hors ADMIN_CIDR. Test depuis web2, qui sort par la Gateway en 135.125.185.205. Attendu : bloqué. Observé : délai dépassé, et 0 paquet capturé sur web1. Couche : groupe de sécurité, aucune règle 22 pour cette adresse.
– 2. Port 8080 de web1 depuis Internet. Attendu : bloqué. Observé : délai dépassé, curl 000. Les paquets arrivent bien sur web1 (vus par tcpdump) : le groupe de sécurité les laisse passer depuis notre adresse d'administration. Couche : UFW dans la VM.
– 3. Accès direct à web2 depuis le poste. Attendu : impossible. Observé : délai dépassé. web2 n'a aucune Floating IP, son adresse 10.4.10.12 est privée. Couche : réseau, pas d'adresse publique. On ne la joint que par rebond via web1.
– 4. Base managée depuis le poste. Attendu : impossible. Observé : le nom DNS donne 10.4.10.208, adresse privée, délai dépassé. Couche : réseau, la base n'a pas d'adresse publique. En plus, --ip-restrictions n'accepte que 10.4.10.0/24.
– 5. Partage NFS depuis une adresse non autorisée. Attendu : impossible. Observé depuis le poste : délai dépassé sur 10.4.10.143:2049. Couche : réseau, adresse privée. Limite du test : pour vérifier la règle d'accès du partage elle-même (seules 10.4.10.11 et .12 autorisées), il faudrait une 3e VM dans le sous-réseau sans règle d'accès. Elle aurait la route mais serait refusée au montage.

Redirection de HTTP vers HTTPS. Réalisé par : X.
Politique L7 GR4-LAB-l7policy-https sur l'écouteur HTTP, action REDIRECT_PREFIX vers https://57.129.72.118, avec la règle PATH STARTS_WITH / (une politique sans règle ne s'applique jamais).
Résultat de curl -sI http://57.129.72.118/login :
HTTP/1.1 302 Found
location: https://57.129.72.118/login
En suivant la redirection (curl -L) : 200 sur https://57.129.72.118/login. Les membres restent ONLINE : la sonde va directement sur le 8080 des web, elle ne passe pas par l'écouteur.
Pourquoi ça ne protège pas la première requête : le navigateur envoie d'abord sa requête en HTTP, en clair. Quelqu'un sur le réseau peut la lire ou la modifier, et répondre à la place du répartiteur, sans jamais rediriger. Le principe de HSTS : le site répond en HTTPS avec un en-tête Strict-Transport-Security, et le navigateur retient qu'il ne doit plus jamais venir en HTTP sur ce site pendant la durée indiquée. Il passe alors en HTTPS tout seul, avant d'envoyer quoi que ce soit. Seule la toute première visite reste exposée (sauf liste de préchargement des navigateurs). Simple App n'envoie pas cet en-tête aujourd'hui. Et HSTS n'a de sens qu'avec un certificat reconnu : avec notre certificat autosigné, le navigateur bloquerait le site.
Conséquence : http://57.129.72.118/health répond maintenant 302 au lieu de 200. Une vérification en HTTP sans suivre les redirections le voit comme une erreur. Gardé en place, comme le demande le sujet.
