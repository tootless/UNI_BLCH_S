import { useState, useEffect, useCallback } from "react";
import { BrowserProvider, Contract, formatEther, getAddress } from "ethers";
import DealArtifact from "./abi/Deal.json";
import "./App.css";

const DEAL_ADDRESS = import.meta.env.VITE_DEAL_ADDRESS;
const ABI = DealArtifact.abi;

type Role = "seller" | "buyer" | "other";

function App() {
  const [account, setAccount] = useState("");
  const [role, setRole] = useState<Role>("other");
  const [contract, setContract] = useState<any>(null);
  const [message, setMessage] = useState("");
  const [loading, setLoading] = useState(false);

  const [products, setProducts] = useState<any[]>([]);
  const [orders, setOrders] = useState<any[]>([]);
  const [invoices, setInvoices] = useState<any[]>([]);

  const [productName, setProductName] = useState("Coffee");
  const [stock, setStock] = useState("100");
  const [price, setPrice] = useState("10000");

  const [productId, setProductId] = useState("0");
  const [quantity, setQuantity] = useState("2");
  const [locationX, setLocationX] = useState("1000");
  const [locationY, setLocationY] = useState("1000");

  const [orderId, setOrderId] = useState("0");
  const [invoiceId, setInvoiceId] = useState("0");

  const [courierAddress, setCourierAddress] = useState("");
  const [courierName, setCourierName] = useState("Courier");
  const [eligibility, setEligibility] = useState("0");
  const [shipmentId, setShipmentId] = useState("0");

  const [disputeId, setDisputeId] = useState("0");
  const [disputeReason, setDisputeReason] = useState("1");
  const [additionalInfo, setAdditionalInfo] = useState("");
  const [evidenceURI, setEvidenceURI] = useState("");


  const updateWallet = useCallback(async (address: string) => {
    if (!window.ethereum || !DEAL_ADDRESS) return;

    try {
      const provider = new BrowserProvider(window.ethereum);
      const network = await provider.getNetwork();

      if (network.chainId !== 31337n) {
        setMessage("Prijunkite MetaMask prie Hardhat Local tinklo.");
        return;
      }

      const signer = await provider.getSigner(address);
      const instance = new Contract(DEAL_ADDRESS, ABI, signer);

      const sellerData = await instance.seller();
      const buyerData = await instance.buyer();

      let detectedRole: Role = "other";

      if (address.toLowerCase() === sellerData[0].toLowerCase()) {
        detectedRole = "seller";
      } else if (address.toLowerCase() === buyerData[0].toLowerCase()) {
        detectedRole = "buyer";
      }

      setAccount(address);
      setRole(detectedRole);
      setContract(instance);
      setMessage(
        detectedRole === "seller"
          ? "Prisijungė pardavėjas."
          : detectedRole === "buyer"
          ? "Prisijungė pirkėjas."
          : "Prisijungė kitas adresas (galimai kurjeris)."
      );

      await loadData(instance);
    } catch (error: any) {
      console.error(error);
      setMessage(error.shortMessage || error.message || "Nepavyko atnaujinti paskyros.");
    }
  }, []);

  useEffect(() => {
    if (!window.ethereum) return;

    const handleAccountsChanged = (accounts: string[]) => {
      if (!accounts || accounts.length === 0) {
        setAccount("");
        setRole("other");
        setContract(null);
        setProducts([]);
        setOrders([]);
        setInvoices([]);
        setMessage("MetaMask piniginė atjungta.");
        return;
      }

      void updateWallet(accounts[0]);
    };

    window.ethereum.on("accountsChanged", handleAccountsChanged);

    return () => {
      window.ethereum?.removeListener(
        "accountsChanged",
        handleAccountsChanged
      );
    };
  }, [updateWallet]);


  async function connectWallet() {
    try {
      if (!window.ethereum) {
        throw new Error("Pirmiausia įsidiekite MetaMask.");
      }

      if (!DEAL_ADDRESS) {
        throw new Error("Trūksta VITE_DEAL_ADDRESS .env faile.");
      }

      const rawAddress = DEAL_ADDRESS.trim();

      if (!/^0x[0-9a-fA-F]{40}$/.test(rawAddress.toLowerCase())) {
        throw new Error("Neteisingas sutarties adresas.");
      }

      const contractAddress = getAddress(rawAddress);

      try {
        await window.ethereum.request({
          method: "wallet_switchEthereumChain",
          params: [{ chainId: "0x7a69" }],
        });
      } catch (error: any) {
        if (error.code === 4902) {
          await window.ethereum.request({
            method: "wallet_addEthereumChain",
            params: [{
              chainId: "0x7a69",
              chainName: "Hardhat Local",
              nativeCurrency: {
                name: "Ether",
                symbol: "ETH",
                decimals: 18,
              },
              rpcUrls: ["http://127.0.0.1:8545"],
            }],
          });
        } else {
          throw error;
        }
      }

      const accounts = await window.ethereum.request({
        method: "eth_requestAccounts",
      }) as string[];

      if (!accounts.length) {
        throw new Error("MetaMask paskyra nepasirinkta.");
      }

      const provider = new BrowserProvider(window.ethereum);
      const code = await provider.getCode(contractAddress);

      if (code === "0x") {
        throw new Error("Nurodytu adresu sutarties nėra.");
      }

      await updateWallet(accounts[0]);
    } catch (error: any) {
      console.error(error);
      setMessage(error.shortMessage || error.message || "Prisijungimo klaida.");
    }
  }


  async function loadData(instance = contract) {
    if (!instance) return;

    try {
      const counters = await instance.getCounters();

      const productList = [];
      const orderList = [];
      const invoiceList = [];

      for (let i = 0; i < Number(counters[0]); i++) {
        const p = await instance.getProduct(i);
        productList.push({
          id: Number(p[0]),
          name: p[1],
          stock: Number(p[2]),
          price: p[3].toString(),
          init: p[4],
        });
      }

      for (let i = 0; i < Number(counters[1]); i++) {
        const o = await instance.getOrder(i);
        orderList.push({
          id: Number(o[0]),
          buyer: o[1],
          productId: Number(o[2]),
          quantity: Number(o[3]),
          total: o[4].toString(),
          status: Number(o[5]),
          init: o[6],
          shipmentId: Number(o[7]),
          courier: o[8],
          shippingFee: o[9].toString(),
          courierFee: o[10].toString(),
          shipmentStatus: Number(o[11]),
        });
      }

      for (let i = 0; i < Number(counters[2]); i++) {
        const inv = await instance.getInvoice(i);
        invoiceList.push({
          id: Number(inv[0]),
          orderId: Number(inv[1]),
          total: inv[2].toString(),
          status: Number(inv[3]),
          init: inv[4],
        });
      }

      setProducts(productList);
      setOrders(orderList);
      setInvoices(invoiceList);
    } catch (error: any) {
      setMessage(error.shortMessage || error.message || "Nepavyko gauti duomenų.");
    }
  }

  async function execute(functionName: string, args: any[] = [], value?: bigint) {
    if (!contract) {
      setMessage("Pirmiausia prijunkite MetaMask.");
      return;
    }

    try {
      setLoading(true);
      setMessage(`Vykdoma operacija: ${functionName}. Patvirtinkite MetaMask lange.`);

      const method = contract.getFunction(functionName);

      const tx = value !== undefined
        ? await method(...args, { value })
        : await method(...args);

      setMessage("Operacija siunčiama į Hardhat tinklą...");

      const receipt = await tx.wait();

      if (!receipt || receipt.status !== 1) {
        throw new Error("Operacija nepavyko.");
      }

      setMessage("Operacija sėkmingai atlikta!");

      await loadData(contract);

    } 
    catch (error: any) {
      console.error("Duomenų įkėlimo klaida:", error);
      setMessage(
        error.shortMessage ||
        error.reason ||
        error.message ||
        "Nepavyko gauti duomenų."
      );
    }
    finally {
      setLoading(false);
    }
  }

  const orderStatuses = [
    "PENDING",
    "CONFIRMED",
    "DELIVERED",
    "COMPLETE",
    "DISPUTED",
    "CANCELLED",
  ];

  const shipmentStatuses = [
    "PENDING",
    "CREATED",
    "LISTED",
    "ASSIGNED",
    "DELIVERING",
    "DELIVERED",
    "RECEIVED",
  ];

  const invoiceStatuses = [
    "UNPAID",
    "FROZEN",
    "PAID",
    "CANCELLED",
    "OVERDUE",
  ];

  return (
    <main className="container">
      <header className="header">
        <div>
          <h1>Deal</h1>
          <p>Prekių užsakymo ir pristatymo sistema</p>
        </div>

        <button onClick={connectWallet} disabled={loading}>
          {account ? "Keisti MetaMask paskyrą" : "Prisijungti su MetaMask"}
        </button>
      </header>

      {message && <div className="message">{message}</div>}

      {account && (
        <section className="panel">
          <h2>Piniginė</h2>
          <p><b>Adresas:</b> {account}</p>
          <p>
            <b>Vaidmuo:</b>{" "}
            {role === "seller" ? "Pardavėjas" : role === "buyer" ? "Pirkėjas" : "Kurjeris arba kitas vartotojas"}
          </p>
          <button onClick={() => loadData()} disabled={loading}>
            Atnaujinti duomenis
          </button>
        </section>
      )}

      {contract && (
        <>
          <section className="panel">
            <h2>Prekės</h2>

            {products.map((p) => (
              <div className="item" key={p.id}>
                <b>#{p.id} – {p.name}</b>
                <span>Likutis: {p.stock}</span>
                <span>Kaina: {p.price} wei</span>
              </div>
            ))}

            {role === "seller" && (
              <div className="form">
                <h3>Įkelti naują prekę</h3>
                <input value={productName} onChange={(e) => setProductName(e.target.value)} placeholder="Prekės pavadinimas" />
                <input type="number" value={stock} onChange={(e) => setStock(e.target.value)} placeholder="Kiekis" />
                <input type="number" value={price} onChange={(e) => setPrice(e.target.value)} placeholder="Kaina (wei)" />
                <button disabled={loading} onClick={() => execute("listProduct", [productName, BigInt(stock), BigInt(price)])}>
                  Įkelti prekę
                </button>
              </div>
            )}
          </section>

          {role === "buyer" && (
            <section className="panel">
              <h2>Pateikti užsakymą</h2>
              <label>Prekės ID</label>
              <input type="number" value={productId} onChange={(e) => setProductId(e.target.value)} />
              <label>Kiekis</label>
              <input type="number" value={quantity} onChange={(e) => setQuantity(e.target.value)} />
              <label>Vietos X koordinatė</label>
              <input type="number" value={locationX} onChange={(e) => setLocationX(e.target.value)} />
              <label>Vietos Y koordinatė</label>
              <input type="number" value={locationY} onChange={(e) => setLocationY(e.target.value)} />
              <button disabled={loading} onClick={() => execute("sendOrder", [
                BigInt(productId),
                BigInt(quantity),
                { x: BigInt(locationX), y: BigInt(locationY), init: true },
              ])}>
                Pateikti užsakymą
              </button>
            </section>
          )}

          <section className="panel">
            <h2>Užsakymai</h2>

            {orders.map((o) => (
              <div className="item column" key={o.id}>
                <b>Užsakymas #{o.id}</b>
                <span>Prekė: #{o.productId}, kiekis: {o.quantity}</span>
                <span>Suma už prekes: {o.total} wei</span>
                <span>Būsena: {orderStatuses[o.status]}</span>
                <span>Siunta: #{o.shipmentId} ({shipmentStatuses[o.shipmentStatus]})</span>
                <span>Kurjeris: {o.courier}</span>
                <span>Pristatymo mokestis: {o.shippingFee} wei</span>
                <span>Kurjerio mokestis: {o.courierFee} wei</span>
              </div>
            ))}

            {role === "seller" && (
              <div className="form">
                <h3>Sąskaita ir užsakymo patvirtinimas</h3>
                <label>Užsakymo ID</label>
                <input type="number" value={orderId} onChange={(e) => setOrderId(e.target.value)} />

                <button disabled={loading} onClick={() => execute("sendInvoice", [BigInt(orderId)])}>
                  Išsiųsti sąskaitą
                </button>
                <button disabled={loading} onClick={async () => {
                  const order = orders.find((o) => o.id === Number(orderId));
                  if (!order) {
                    setMessage("Užsakymas nerastas. Atnaujinkite duomenis.");
                    return;
                  }
                  await execute("confirmOrder", [BigInt(order.productId), BigInt(orderId)]);
                }}>
                  Patvirtinti užsakymą
                </button>
              </div>
            )}

            {role === "buyer" && (
              <div className="form">
                <h3>Apmokėti sąskaitą arba atšaukti užsakymą</h3>
                <label>Sąskaitos ID</label>
                <input type="number" value={invoiceId} onChange={(e) => setInvoiceId(e.target.value)} />

                <button disabled={loading} onClick={async () => {
                  const invoice = invoices.find((i) => i.id === Number(invoiceId));
                  if (!invoice) {
                    setMessage("Sąskaita nerasta. Atnaujinkite duomenis.");
                    return;
                  }
                  await execute("payInvoice", [BigInt(invoiceId)], BigInt(invoice.total));
                }}>
                  Apmokėti sąskaitą
                </button>

                <button disabled={loading} className="danger" onClick={() => execute("cancelUnconfirmedOrder", [BigInt(orderId)])}>
                  Atšaukti nepatvirtintą užsakymą
                </button>
              </div>
            )}
          </section>

          <section className="panel">
            <h2>Sąskaitos</h2>
            {invoices.map((i) => (
              <div className="item" key={i.id}>
                <b>Sąskaita #{i.id}</b>
                <span>Užsakymas: #{i.orderId}</span>
                <span>Suma: {i.total} wei</span>
                <span>Būsena: {invoiceStatuses[i.status]}</span>
              </div>
            ))}
          </section>

          {role === "seller" && (
            <section className="panel">
              <h2>Kurjerių valdymas</h2>
              <div className="form">
                <label>Kurjerio piniginės adresas</label>
                <input value={courierAddress} onChange={(e) => setCourierAddress(e.target.value)} placeholder="0x..." />
                <label>Kurjerio vardas</label>
                <input value={courierName} onChange={(e) => setCourierName(e.target.value)} />
                <label>Tinkamumas</label>
                <select value={eligibility} onChange={(e) => setEligibility(e.target.value)}>
                  <option value="0">B2C</option>
                  <option value="1">B2B</option>
                </select>
                <button disabled={loading} onClick={() => execute("registerCourier", [
                  courierAddress,
                  courierName,
                  Number(eligibility),
                ])}>
                  Registruoti kurjerį
                </button>
              </div>

              <div className="form">
                <h3>Paskelbti pristatymo užduotį</h3>
                <label>Siuntos ID</label>
                <input type="number" value={shipmentId} onChange={(e) => setShipmentId(e.target.value)} />
                <button disabled={loading} onClick={() => execute("listJob", [
                  BigInt(shipmentId),
                  BigInt(orderId),
                ])}>
                  Paskelbti užduotį
                </button>
              </div>
            </section>
          )}

          {role !== "seller" && role !== "buyer" && (
            <section className="panel">
              <h2>Kurjerio veiksmai</h2>
              <label>Siuntos ID</label>
              <input type="number" value={shipmentId} onChange={(e) => setShipmentId(e.target.value)} />

              <button disabled={loading} onClick={() => execute("assignCourier", [BigInt(shipmentId)])}>
                Pasiimti užduotį
              </button>
              <button disabled={loading} onClick={() => execute("beginDelivery", [BigInt(shipmentId)])}>
                Pradėti pristatymą
              </button>
              <button disabled={loading} onClick={() => execute("completeDelivery", [
                BigInt(shipmentId),
                BigInt(orderId),
              ])}>
                Užbaigti pristatymą
              </button>
            </section>
          )}

          {role === "buyer" && (
            <section className="panel">
              <h2>Pristatymo gavimas</h2>
              <label>Siuntos ID</label>
              <input type="number" value={shipmentId} onChange={(e) => setShipmentId(e.target.value)} />
              <label>Užsakymo ID</label>
              <input type="number" value={orderId} onChange={(e) => setOrderId(e.target.value)} />
              <button disabled={loading} onClick={() => execute("claimDelivery", [
                BigInt(shipmentId),
                BigInt(orderId),
              ])}>
                Patvirtinti, kad gavau siuntą
              </button>
            </section>
          )}

          {role === "seller" && (
            <section className="panel">
              <h2>Užsakymo užbaigimas</h2>
              <label>Užsakymo ID</label>
              <input type="number" value={orderId} onChange={(e) => setOrderId(e.target.value)} />
              <button disabled={loading} onClick={() => execute("completeOrder", [BigInt(orderId)])}>
                Užbaigti užsakymą
              </button>
            </section>
          )}

          <section className="panel">
            <h2>Išmokos</h2>
            <p>Šiuo adresu sukauptas atlygis bus parodytas žemiau.</p>
            <button disabled={loading} onClick={async () => {
              try {
                const amount = await contract.payouts(account);
                setMessage(`Galima atsiimti: ${formatEther(amount)} ETH`);
              } catch (error: any) {
                setMessage(error.message);
              }
            }}>
              Patikrinti išmoką
            </button>
            <button disabled={loading} onClick={() => execute("releasePayment", [BigInt(orderId)])}>
              Atsiimti išmoką
            </button>
          </section>

          {role === "buyer" && (
            <section className="panel">
              <h2>Atidaryti ginčą</h2>
              <label>Užsakymo ID</label>
              <input type="number" value={orderId} onChange={(e) => setOrderId(e.target.value)} />
              <label>Ginčo priežastis</label>
              <select value={disputeReason} onChange={(e) => setDisputeReason(e.target.value)}>
                <option value="1">NOT_DELIVERED</option>
                <option value="2">DAMAGED</option>
                <option value="3">WRONG_PRODUCT</option>
                <option value="4">CANCEL_REQUEST</option>
                <option value="5">OTHER</option>
              </select>
              <button disabled={loading} onClick={() => execute("disputeOrder", [
                BigInt(orderId),
                Number(disputeReason),
              ])}>
                Atidaryti ginčą
              </button>

              <h3>Pateikti papildomą informaciją</h3>
              <label>Ginčo ID</label>
              <input type="number" value={disputeId} onChange={(e) => setDisputeId(e.target.value)} />
              <textarea value={additionalInfo} onChange={(e) => setAdditionalInfo(e.target.value)} placeholder="Paaiškinkite situaciją..." />
              <input value={evidenceURI} onChange={(e) => setEvidenceURI(e.target.value)} placeholder="Įrodymų nuoroda (nebūtina)" />
              <button disabled={loading} onClick={() => execute("submitDisputeInfo", [
                BigInt(disputeId),
                additionalInfo,
                evidenceURI,
              ])}>
                Pateikti informaciją
              </button>
            </section>
          )}

          {role === "seller" && (
            <section className="panel">
              <h2>Ginčų peržiūra ir sprendimas</h2>
              <label>Ginčo ID</label>
              <input type="number" value={disputeId} onChange={(e) => setDisputeId(e.target.value)} />
              <button disabled={loading} onClick={() => execute("reviewDispute", [BigInt(disputeId)])}>
                Peržiūrėti ginčą
              </button>
              <button disabled={loading} onClick={() => execute("resolveManualDispute", [
                BigInt(disputeId),
                true,
              ])}>
                Patvirtinti pinigų grąžinimą
              </button>
              <button disabled={loading} onClick={() => execute("resolveManualDispute", [
                BigInt(disputeId),
                false,
              ])}>
                Atmesti pinigų grąžinimą
              </button>
            </section>
          )}
        </>
      )}
    </main>
  );
}

export default App;
