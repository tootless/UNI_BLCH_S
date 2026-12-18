# Dependencies
Reikia:  
- `Node.js`,
- `npm`.
- MetaMask naršyklės plėtinys.

Visi idiegiami komanda:  
`npm install`

# Paleidimo apzvalga

# Paleidimas Hardhat lokaliame tinkle
`npx hardhat node`

Projekte naudoti tinklo parametrai:  
- RPC adresas: http://127.0.0.1:8545;
- Chain ID: 31337;
- tinklo pav. MetaMask piniginėje: hardhat local.

## Paskyru duomenys
Hardhat sugeneruoja testines paskyras su ETH. Demo paskyros:
- Paskyra 0 – pardavėjas (sutarties owner);
- Paskyra 1 – pirkėjas;
- Paskyra 2 – kurjeris.

MetaMask paskyros importuojamos naudojant atitinkamus **privačiuosius raktus**, kuriuos pateikia Hardhat lokalaus tinklo terminalas (padarius `npx hardhat node`).  
Kurjerio paskyrą pardavėjas turi užregistruoti per interneto sąsają.

# Instrukcija
Svarbu: dependencies (MetaMask ir Hardhat tinklo setup) turi buti ispildytos pries siuos zingsnius.  
### 1:
Viename terminale:  
`npx hardhat compile`
`npx hardhat run scripts/deploy.ts --network localhost`

Diegimo metu sukuriama Deal.sol. Terminale pateikiami sutarties, pardavėjo ir pirkėjo adresai.

### 2:
**SVARBU:**
- Gautas sutarties adresas TURI BUTI įrašomas be kabliataskiu ar papildomu simboliu į projekto šaknyje esantį .env failą:  
`VITE_DEAL_ADDRESS=0x...`  
- Sutarties ABI gaunamas iš Hardhat kompiliavimo metu sugeneruoto artefakto:
`artifacts/contracts/Deal.sol/Deal.json`  
Si reikia tiesiog nukopijuoti i `frontend/src/abi` ir tik tuomet testi zingsnius.

### 3:
Lokalus tinklas paleidziamas (rekomenduoju) atskirame terminale - esme yra tureti 2 terminalus atidarytus:
`npx hardhat node`

### 4:
Sąsaja paleidžiama ne tinklo terminale:  
`npm run dev`

Naršyklėje atidaromas Vite pateiktas adresas (paprastai http://localhost:5173).  
Sioje vietoje bus tikrinama MetaMask paskyra (wallet), kurios prijungtos prie tinklo.

# Demonstracijos paleidimas nuo pradinės būsenos

1. Sustabdyti anksčiau paleistą Hardhat tinklą `(Ctrl + C)` terminale.
2. Iš naujo paleisti `npx hardhat node`.
3. Iš naujo įdiegti sutartį komanda `npx hardhat run scripts/deploy.ts --network localhost`.
4. Atnaujinti .env faile esantį `VITE_DEAL_ADDRESS` nauju sutarties adresu.
5. Paleisti interneto sąsają su `npm run dev`.
6. MetaMask pasirinkti pardavėjo, pirkėjo arba kurjerio paskyrą.

# Automatiniai testai

Paleidžiami komanda:
`npx hardhat test`  

- Yra sukuriamas atskiras testavimo tinklas -> prieš juos paleidžiant nereikia atskirai vykdyti `npx hardhat node`.
- Kiekvienas testas gauna naują sutarties pavyzdi, todėl vieno testo pakeista būsena netrukdo kitam.

## Testu struktura pagal uzduoties aprasa:
|          Užduoties reikalavimas          |                               Testas                              |
|:----------------------------------------:|:-----------------------------------------------------------------:|
| Sėkminga pagrindinio proceso eiga        | whole order fulfillment flow                                      |
| Dalyvių teisės ir svetimos paskyros      | permissions and invalid data, courier permissions and eligibility |
| Netinkami duomenys                       | permissions and invalid data                                      |
| Veiksmų tvarka ir pakartotiniai veiksmai | incorrect action order and repeated actions                       |
| Atšaukimo scenarijus                     | buyer cancels an unconfirmed paid order                           |
| Lėšų apskaita                            | Pagrindinis procesas ir manual dispute and payout accounting      |

## Neigiami testu rezultatai v0.2
Testai buvo parasyti su originalia logika mintyse, negalvojant apie smart contract galimas klaidas - taip pat, atitinkami klaidu pataisymai palikti v0.3.

Rezultatai:
```bash
✔ Deal: whole order fulfillment flow

  ✔ Deal: permissions and invalid data

  1) Deal: incorrect action order and repeated actions

  ✔ Deal: buyer cancels an unconfirmed paid order

  2) Deal: courier permissions and eligibility

  3) Deal: manual dispute and payout accounting
  ```

Rezultatas `incorrect action order and repeated actions`:
- claimDelivery() funkcija pakeičia užsakymo būseną į **DELIVERED**, bet nepakeičia siuntos būsenos iš **DELIVERED** į **RECEIVED**. Todėl antras claimDelivery() iškvietimas pagal dabartinę sutarties logiką taip pat sėkmingas.

## Izvalgos
Testus po pirmo paleidimo reikejo padaryti taip, kad jie specialiai netikrintu kai kuriu logiskai klaidingu vietu, pvz. 

# DApp architektura
- Statinis smart contract adresas + ABI


## Technologijos

- Solidity (0.8.30);
- React (19.3.1) + TypeScript (~7.0.2) + Vite (8.4.3)- vartotojo sąsajai.
- ethers.js (6.17.0) – ryšiui su smart contract (Deal.sol).
- MetaMask – piniginės prijungimui ir operacijų pasirašymui.
- Hardhat 3 – lokaliam tinklui.

`package.json` galima rasti irankiu versijas.

# Smart Contract - B2C and B2B order fulfillment - v0.1
`Deal.sol`

## Svarbus strukturiniai dalykai
- Kurjeris yra dalis Pardavejo imones, kurjerio profilis sukuriamas tik pardavejo
- Deal.sol visuomet laiko ir turi paskirstes visas payouts (balansus), tik pabaigoje jie yra paleidziami su `releasePayment` - tai veikia withdrawal budu, kas reiskia, kad atitinkami pinigai gali likti ju paskyrose. Nera numatyta, kad kazkada pradings ar kitaip bus apdoroti
- Darbas veikia tiesiog vietiniame tinkle su hardhat ir ether.js biblioteka
- Kiekvienas Buyer turi BuyerType, kuris nusako didele dali taisykliu, taciau sioje versijoje teisingiau, nors vis tiek ne pilnai, ispildytas yra tik B2C tipas.
- Gincu pabaigos: refunds. Kadangi kontrakte yra laikomi balansai, yra automatiskai paskirstomos lesos ir taip uztikrinamas saugumas 

![alt text](diagrams/B2C_sqd.drawio.png);

## Main flow
- Cia pateikiamas pagrindinis sistemos scenarijus, jis is idejos yra panasus i https://medium.com/coinmonks/build-a-smart-contract-to-sell-goods-6cf73609d25 pavyzdi, taciau isplestas.

1. Pardavėjas paskelbia prekę ir kainą.
2. Pirkėjas užsako prekę, sukuria order.
3. Pirkėjas sumoka į sutartį.
4. Kol pardavėjas nepatvirtino užsakymo, pirkėjas gali jį atšaukti ir susigrąžinti mokėjimą.
5. Pirkėjas patvirtina užsakymą, tuomet lėšos paskirstomos sutartyje.
6. Sukuriamas shipment, susiejamas su order
7. Pardavėjas sukuria job listing - jis pasiekiamas kurjeriams
8. Bet kuris TINKAMAS kurjeris priskiria save tam job.
9. Kurjeris pradeda delivery - BuyerType nusako kur bus drop off.
10. Kurjeris uzbaigia delivery
11. Buyer patvirtina delivery, t.y. atsiima prekes. 
    - Patvirtinimas sioje sistemoje yra manual dalykas, nera dideles prasmes kurti automatini patvirtinima, todel kad realiame scenarijuje butu taip:
        - BuyerType = B2C: Buyer atsiima preke is pastomato. Pastomatas pats konfirmuoja delivery.
        - BuyerType = B2B: kurjeris atvaziuoja i custom lokacija ir surenka Buyer parasa, taip ivyktu konfirmacija.
12. Pabaigoje yra sumokama i visu paskyras priklausant nuo visko, gincu rezoliucijos taip pat turi mokescius, tuomet Buyer ir Courier gali atsiimti pinigus withdrawal metodu, o Seller, kuris yra Deal.sol owner, tiesiog turetu gauti.
 
## Gincu handling flow
Gincas gali buti atidarytas bet kuriuo metu, bet taisykles priklauso nuo konkretaus ginco logikos. Pavyzdziui, negalima teigti, kad "wrong product", jeigu nebuvo atsiimtas produktas.  

Gincai gali buti automatiniai ir manually reviewed. Issprendziamos tokios gincu priezastys su tokiais rezultatais:
- Automatiskai:
    - Not delivered, rezultatas: full refund.
    - Cancel, rezultatas priklauso nuo to, ar jau delivery pradeta: full arba partial refund.
- Manually:
    - Damaged,
    - Wrong product,
    - Other

Manually reviewed gincai turi toki flow:
1. Buyer atsiuncia additional info: string ir link to picture (jei reikia)
2. Seller reviews, pasirenka ar duoti full refund, ar nieko
3. Issiunciamos lesos arba tiesiog sukuriamas event, kad Buyer galetu gauti atsakyma

## Testu veikimas
- Testai praeina pro visa main flow
- Taip pat patikrina viena neteisinga veiksma

## Testu konfiguracija
- Testams naudojamas `hardhat` ir `ether`

- Deal.sol pasidare per didelis EVM'ui (>24KiB), tad reikejo pritaikyti hardhat optimizacija:
```bash
    optimizer: {
        enabled: true,
        runs: 200,
      },
```
