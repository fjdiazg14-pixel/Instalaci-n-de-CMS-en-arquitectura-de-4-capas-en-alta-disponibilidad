Vagrant.configure("2") do |config|
  config.vm.box = "debian/bookworm64"

  nodos = [
    { id: "datos1", name: "serverdatosFranciscoJavier",  ip: "192.168.50.41", role: "bootstrap" },
    { id: "datos2", name: "serverdatos2FranciscoJavier", ip: "192.168.50.42", role: "join" },
    { id: "datos3", name: "serverdatos3FranciscoJavier", ip: "192.168.50.43", role: "join" }
  ]

  nodos.each do |nodo|
    config.vm.define nodo[:id] do |db|
      db.vm.hostname = nodo[:name]
      db.vm.network "private_network", ip: nodo[:ip], virtualbox__intnet: "red_ha"
      db.vm.provider "virtualbox" do |vb|
        vb.name = nodo[:name]
        vb.memory = "768"
        vb.cpus = 1
      end
      db.vm.provision "shell", path: "provision/galera.sh", args: [nodo[:ip], nodo[:role]]
    end
  end

  config.vm.define "proxybbdd" do |px|
    px.vm.hostname = "proxyBBDDFranciscoJavier"
    px.vm.network "private_network", ip: "192.168.50.30", virtualbox__intnet: "red_ha"
    px.vm.provider "virtualbox" do |vb|
      vb.name = "proxyBBDDFranciscoJavier"
      vb.memory = "512"
      vb.cpus = 1
    end
    px.vm.provision "shell", path: "provision/haproxy.sh"
  end

  config.vm.define "nfs" do |nfs|
    nfs.vm.hostname = "serverNFSFranciscoJavier"
    nfs.vm.network "private_network", ip: "192.168.50.25", virtualbox__intnet: "red_ha"
    nfs.vm.provider "virtualbox" do |vb|
      vb.name = "serverNFSFranciscoJavier"
      vb.memory = "512"
      vb.cpus = 1
    end
    nfs.vm.provision "shell", path: "provision/nfs_php.sh"
  end

  webs = [
    { id: "web1", name: "serverweb1FranciscoJavier", ip: "192.168.50.21" },
    { id: "web2", name: "serverweb2FranciscoJavier", ip: "192.168.50.22" }
  ]

  webs.each do |w|
    config.vm.define w[:id] do |web|
      web.vm.hostname = w[:name]
      web.vm.network "private_network", ip: w[:ip], virtualbox__intnet: "red_ha"
      web.vm.provider "virtualbox" do |vb|
        vb.name = w[:name]
        vb.memory = "512"
        vb.cpus = 1
      end
      web.vm.provision "shell", path: "provision/webserver.sh"
    end
  end

  config.vm.define "balanceador" do |bal|
    bal.vm.hostname = "balanceadorFranciscoJavier"
    bal.vm.network "private_network", ip: "192.168.50.10", virtualbox__intnet: "red_ha"
    bal.vm.network "forwarded_port", guest: 80, host: 8080
    bal.vm.provider "virtualbox" do |vb|
      vb.name = "balanceadorFranciscoJavier"
      vb.memory = "512"
      vb.cpus = 1
    end
    bal.vm.provision "shell", path: "provision/balancer.sh"
  end
end
