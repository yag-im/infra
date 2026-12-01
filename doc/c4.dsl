workspace "yag" {
    model {
        gamer = person "Gamer"
        yag = softwareSystem "Cloud Gaming Platform" "Allows users to play games instantly in their browsers" {            
            datastor = container "Data Storage" "Ports sources and games bundles storage" "SSD/HDD" "Storage"
            jobs = container "Async Jobs" "Asynchronous jobs: trimming orphaned sessions/containers" "schedule" "Jobs"
            jukebox = container "Jukebox" "Games runner and WebRTC streamer" "WebRTC" {
                streamd = component "streamd" "WebRTC streaming daemon" "gstreamer" "WebRTC"
                runner = component "Game Runner" "" "dosbox, scummvm, wine, retroarch, qemu"
            }
            ports = container "Ports" "Yag ports collection (games installers)" {
                dosboxRunner = component "DosBox Runner"
                scummvmRunner = component "ScummVM Runner"
                wineRunner = component "Wine Runner"
                retroarchRunner = component "RetroArch Runner"
                qemuRunner = component "QEMU Runner"
            }
            scrapers = container "Scrapers Service" "Online Game DBs scrapers" "Python" "Tool" {
                agScraper = component "AdventureGamers Scraper" "Scrapes HTML pages from https://adventuregamers.com/"
                igdbScraper = component "IGDB Scraper" "Parses IGDB using API: https://api-docs.igdb.com/" "Python"
                mgScraper = component "MobyGames Scraper" "Scrapes HTML pages from https://www.mobygames.com/" "Python"
                qzScraper = component "QuestZone Scraper" "Scrapes HTML pages from https://questzone.ru/" "Python"
            }
            sigsvc = container "Signaling Service" "WebRTC Signaling Service" "aiohttp and WebSockets" "WebRTC"
            spa = container "Single-Page Application" "Provides cloud gaming platform functionality via the web browser." "NextJs" "Web Browser"
            sqldb = container "SQL Database" "Stores yag data: users and games info" "PostgreSQL" "Database"              
            webapp = container "Web Application" "Delivers the static content and the single page application" "Web,NextJs"
            webproxy = container "Web Proxy Service" "Web Proxy Server" "nginx" "Web,Proxy"
            webapi = container "Web API Service" "Authentication, public apps catalog" "Flask" "Web" {
                authController = component "Authentication Controller" "Allows users to sign in to the system" "Flask"                
            }
            yagsvc = container "Yag Service" "Accounts (users, OAuth tokens), apps (search, run, pause, resume, stop), jukebox cluster and containers management, ports publishing, sessions" "FastAPI" "REST API"
        }

        gamer -> yag "Uses"        
        jobs -> yagsvc "Queries" "JSON/HTTPS"
        jukebox -> datastor "Mounts"
        ports -> yagsvc "Uses" "JSON/HTTPS" {
            tags "Dev"
        }
        ports -> datastor "Uses" {
            tags "Dev"
        }
        scrapers -> sqldb "Initializes" "SQL"
        sigsvc -> yagsvc "Queries" "JSON/HTTPS"
        spa -> webproxy "Queries" "JSON/HTTPS"
        streamd -> sigsvc "Communicates" "WebSockets"   
        streamd -> spa "Streams" "WebRTC"
        webproxy -> webapp "Proxies '/' queries" "JSON/HTTPS"
        webproxy -> webapi "Proxies '/api' queries" "JSON/HTTPS"
        webproxy -> sigsvc "Proxies '/webrtc' queries" "WebSockets"
        webapi -> yagsvc "Queries" "JSON/HTTPS"
        webapp -> webapi "Queries" "JSON/HTTP"
        yagsvc -> jukebox "Operates" "JSON/HTTPS"
        yagsvc -> sqldb "Queries" "SQL"

        deploymentEnvironment "DevelopmentFull" {            
            deploymentNode "Developer Laptop" "" "Linux, MS Windows or Apple macOS" {
                deploymentNode "Data Storage" "" "Docker" {
                    dataStorageNodeInstance = containerInstance datastor
                }
                deploymentNode "Jukebox" "" "Docker" {
                    devJukeboxNodeInstance = containerInstance jukebox
                }
                deploymentNode "SQL DB Server" "" "Docker" {
                    deploymentNode "Database Server" "" "PostgreSQL" {
                        devSqlDbInstance = containerInstance sqldb
                    }
                }                
                deploymentNode "Web Browser" "" "Chrome, Firefox, Safari, or Edge" {
                    devSpaInstance = containerInstance spa
                }
                deploymentNode "Web Proxy" "" "Docker" {
                    webproxyInstance = containerInstance webproxy
                }
                deploymentNode "IDE" "" "VSCode or IntelliJ IDEA" {
                    deploymentNode "jobs" "" "devcontainer" {
                        deploymentNode "Python" "" "schedule" {
                            devJobsInstance = containerInstance jobs
                        }
                    }

                    deploymentNode "ports" "" "devcontainer" {
                        deploymentNode "gunicorn" "" "Flask" {
                            devPortsInstance = containerInstance ports
                        }
                    }

                    deploymentNode "sigsvc" "" "devcontainer" {
                        deploymentNode "aiohttp" "" "WebSockets" {
                            devSigSvcInstance = containerInstance sigsvc
                        }
                    }

                    deploymentNode "webapp" "" "devcontainer" {
                        deploymentNode "NextJS" "" "" {
                            devWebAppInstance = containerInstance webapp
                        }
                    }

                    deploymentNode "webapi" "" "devcontainer" {
                        deploymentNode "gunicorn" "" "Flask" {
                            devWebApiInstance = containerInstance webapi
                        }
                    }

                    deploymentNode "yagsvc" "" "devcontainer" {
                        deploymentNode "uvicorn" "" "FastAPI" {
                            devYagSvcInstance = containerInstance yagsvc
                        }
                    }
                }
            }
        }
    }

    views {

        container yag "ContainersView" {
            include *
            autolayout lr
        }
        

        deployment yag "DevelopmentFull" {
            include *
            exclude relationship.tag==Prod
            autoLayout lr
            description "Development Mode - All Services"
        }

        styles {
            element "REST API" {
                background #E785F0
                shape Hexagon
            }
            element "Web" {
                background #E785F0
                shape Hexagon
            }
            element "WebRTC" {
                background #15B947
                shape Hexagon
            }
            element "Component" {
                background #85bbf0
                color #000000
            }
            element "Container" {
                background #438dd5
                color #ffffff
            }
            element "Database" {
                shape Cylinder
            }
            element "Storage" {
                shape Cylinder
            }
            element "Web Browser" {
                shape WebBrowser
            }            
        }
    }
}