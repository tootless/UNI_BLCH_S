# Dependencies
Reikia `node.js`

# Paleidimas
Komandas rasyti sio projekto (idiegto pas jus) pagrindineje direktorijoje

## Lokaliame testavimo tinkle, naudojant MetaMask paskyra

(1.)
## Kompiliuoti ir idiegti smart contract lokaliame tinkle
`npx hardhat compile`
`npx hardhat run scripts/Deploy.ts`

## Local network

### (2.) Terminalas 1:
`npx hardhat node`

### (3.) Terminalas 2:
`npx hardhat compile`

# DApp architektura
- Statinis smart contract adresas + ABI

## Technologijos

- React + TypeScript + Vite – vartotojo sąsaja.
- ethers.js – ryšiui su smart contract (Deal.sol).
- MetaMask – piniginės prijungimui ir operacijų pasirašymui.
- Hardhat – lokaliam tinklui.

# Smart Contract - B2C and B2B order fulfillment - v0.1
`Deal.sol`

## Svarbus strukturiniai dalykai
- Kurjeris yra dalis Pardavejo imones, kurjerio profilis sukuriamas tik pardavejo
- Deal.sol visuomet laiko ir turi paskirstes visas payouts (balansus), tik pabaigoje jie yra paleidziami su `releasePayment` - tai veikia withdrawal budu, kas reiskia, kad atitinkami pinigai gali likti ju paskyrose. Nera numatyta, kad kazkada pradings ar kitaip bus apdoroti
- Darbas veikia tiesiog vietiniame tinkle su hardhat ir ether.js biblioteka
- Kiekvienas Buyer turi BuyerType, kuris nusako didele dali taisykliu, taciau sioje versijoje teisingiau, nors vis tiek ne pilnai, ispildytas yra tik B2C tipas.
- Gincu pabaigos: refunds. Kadangi kontrakte yra laikomi balansai, yra automatiskai paskirstomos lesos ir taip uztikrinamas saugumas 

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
