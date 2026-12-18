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

# Versijos 0.3 pakeitimai

## Transakcijų ir gas sąnaudų analizė
Analizuotos sios operacijos:  
1. listProduct() – pardavėjas įregistruoja produktą.
2. sendOrder() – pirkėjas sukuria užsakymą.
3. sendInvoice() – pardavėjas išrašo sąskaitą.
4. payInvoice() – pirkėjas apmoka sąskaitą.
5. getOrder() – nuskaitomi užsakymo duomenys per eth_call.

Aktualus transakciju duomenys:  
- Kiekis: 2
- Vieneto kaina: 10 000 wei
- Pristatymo mokestis: 1 502 wei
- Kurjerio mokestis: 500 wei
- Bendra sąskaitos suma: 22 002 wei

## Rezultatai

Gas reikšmės gautos iš patvirtintų transakcijų kvitų (`transaction receipts`)  
Galima tiesiog paleisti ir be tinklo:
```bash
npx hardhat test test/deal.gas.test.js
```

## Transakcijų gas analizė

| Sutarties funkcija | Kokius duomenis keicia | Faktiskai sunaudotas gas (`gasUsed`) |
|---|---|---:|
| `listProduct()` | Sukuria produkta su, turi pav., kieki, kaina, padidina `productseq`. | **141296** |
| `sendOrder()` | Sukuria uzsakyma ir siunta, iraso pirkeja, kieki, vieta, mokescius, buseną. Padidina `orderseq` ir `shipmentseq`. | **514195**|
| `sendInvoice()` | Sukuria sąskaitą, susieja ją su uzsakymu, iraso suma, mokejimo termina. |    **177466** |
| `payInvoice()` | Pakeicia sąskaitos būseną į `PAID` ir iraso gauta ETH suma t uzsakymo balansa (`orderEscrow`). | **64453** |
| `confirmOrder()` | Pakeicia uzsakymo busena i `CONFIRMED`, sumazina produkto likuti, paskirsto seller priklausancia suma. | **105634** |

## Duomenų skaitymas per eth_call

Duomenų skaitymui panaudota funkcija:
`getOrder(0)`

Ji grąžina užsakymo informaciją. Kadangi funkcija yra pažymėta `view`, ji tik skaito išmaniosios sutarties būseną ir jos nekeičia (readonly).

Dėl to vartotojui nereikia mokėti, nors ir skaičiavimai kažkada įvyko. Nes reader neatlieka skaičiavimų, tik writer.

## Paleidimas
`npx hardhat test test/deal.gas.test.js`

## 1. Smart contract logikos klaidos
### ChatGPT Free modelio isskirtos pagrindines logikos problemos
1. Pakartotinis pristatymo patvirtinimas. claimDelivery() pakeičia tik užsakymo būseną, bet ne siuntos būseną į RECEIVED. Dėl to pirkėjas gali patvirtinti tą pačią siuntą kelis kartus.
2. Nesusieti užsakymo ir siuntos būsenų pakeitimai. beginDelivery() ir completeDelivery() keičia siuntos būseną, bet ne orders[...].order_shipment.status. Dėl to ginčų sprendimo logika gali naudoti pasenusią būseną.
3. Neužtikrinamas perduodamų ID sutapimas. Pavyzdžiui, completeDelivery(shipment_id, order_id) nepatikrina, ar nurodytas užsakymas iš tikrųjų priklauso tai siuntai.
4. Netikslus išmokų apskaitos valdymas. releasePayment() išmoka visą naudotojo payouts balansą, nors pažymi, kad išmokėtas tik vieno užsakymo mokėjimas. Tai gali neteisingai paveikti kitų užsakymų lėšas.
5. Ginčo sprendimas neužbaigia užsakymo būsenos. Net ir patvirtinus grąžinimą, užsakymas lieka DISPUTED, todėl pirkėjas negali pasiimti jam priskirtų lėšų per releasePayment().

TLDR: Klaidos yra busenu valdyme (ypac gincu handling ir payment withdrawal) ir requirement patikrinimuose (ju per mazai, neapima visu svarbiu dalyku).

## 2. Automatiniu testu klaidos - v0.3
Tikslas: isplesti testus, kad veiktu su istaisyta logika (plius patikrintu kai kuriuos konkrecius ivykius is pataisytu)

### Izvalgos, rezultatai
- (1.) Visi logikos punktai Deal.sol buvo pataisyti. Perzvelgus koda, priimiau kiekviena pasiulyma, todel kad sis modelis turejo visa musu pokalbiu, apie versijas 0.1 bei 0.2, istorija, tad zino konkreciai kokia yra mano projektuota logika. 
- (2.) Nauji testai buvo atlikti ir praejo, kaip aprasyta zemiau.

### Uzklausa
Uzklausa buvo labai iprasta

# Automatiniai testai

Paleidžiami komanda:
`npx hardhat test test/deal.gas.test.js`  

- Yra sukuriamas atskiras testavimo tinklas -> prieš juos paleidžiant nereikia atskirai vykdyti `npx hardhat node`.
- Kiekvienas testas gauna naują sutarties pavyzdi, todėl vieno testo pakeista būsena netrukdo kitam.

## Testu rezultatai v0.3

Rezultatai:
```bash
  ✔ Deal: whole order fulfillment flow (96ms)

  ✔ Deal: payouts are released per order

  ✔ Deal: permissions and invalid data

  ✔ Deal: incorrect action order and repeated actions

  ✔ Deal: buyer cancels an unconfirmed paid order

  ✔ Deal: courier permissions and eligibility

  ✔ Deal: manual dispute and payout accounting


7 passing (7 nodejs)
```

Taigi, pasiteisino.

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
