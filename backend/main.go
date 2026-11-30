package main

import (
	"context"
	"encoding/json"
	"log"
	"net/http"
	"os"
	"time"

	"go.mongodb.org/mongo-driver/bson"
	"go.mongodb.org/mongo-driver/bson/primitive"
	"go.mongodb.org/mongo-driver/mongo"
	"go.mongodb.org/mongo-driver/mongo/options"
)

const deliveryFee = 30

type MenuItem struct {
	ID          string `json:"id"`
	Name        string `json:"name"`
	Description string `json:"description"`
	Category    string `json:"category"`
	Emoji       string `json:"emoji"`
	Price       int    `json:"price"`
}

var menu = []MenuItem{
	{"p1", "Margherita Pizza", "Classic cheese and tomato on a thin crust", "Pizza", "🍕", 249},
	{"p2", "Farmhouse Pizza", "Loaded with capsicum, onion, corn and mushroom", "Pizza", "🍕", 349},
	{"b1", "Veg Burger", "Crispy veg patty with fresh lettuce and sauce", "Burgers", "🍔", 129},
	{"b2", "Chicken Burger", "Juicy grilled chicken with cheese slice", "Burgers", "🍔", 179},
	{"i1", "Paneer Butter Masala", "Creamy tomato gravy with soft paneer", "Indian", "🍛", 219},
	{"i2", "Chicken Biryani", "Fragrant basmati rice with spiced chicken", "Indian", "🍚", 249},
	{"i3", "Masala Dosa", "Crispy dosa with potato filling and chutney", "Indian", "🥞", 99},
	{"i4", "Veg Thali", "Roti, sabzi, dal, rice and sweet", "Indian", "🍱", 199},
	{"s1", "French Fries", "Golden, crispy and lightly salted", "Snacks", "🍟", 99},
	{"s2", "Veg Sandwich", "Grilled with veggies and green chutney", "Snacks", "🥪", 119},
	{"s3", "White Sauce Pasta", "Creamy penne with herbs and cheese", "Snacks", "🍝", 189},
	{"d1", "Cold Coffee", "Chilled and creamy with a scoop of ice cream", "Drinks", "🥤", 129},
	{"d2", "Fresh Lime Soda", "Sweet or salted, your choice", "Drinks", "🍋", 79},
	{"d3", "Mango Shake", "Thick shake made from ripe mangoes", "Drinks", "🥭", 119},
	{"t1", "Chocolate Brownie", "Warm, gooey and full of chocolate", "Desserts", "🍫", 129},
	{"t2", "Gulab Jamun", "Two soft syrupy dumplings", "Desserts", "🍮", 89},
	{"t3", "Ice Cream Sundae", "Vanilla, chocolate sauce and nuts", "Desserts", "🍨", 149},
}

type OrderItem struct {
	ItemID string `bson:"item_id" json:"item_id"`
	Name   string `bson:"name" json:"name"`
	Price  int    `bson:"price" json:"price"`
	Qty    int    `bson:"qty" json:"qty"`
}

type Order struct {
	ID           primitive.ObjectID `bson:"_id,omitempty" json:"id"`
	CustomerName string             `bson:"customer_name" json:"customer_name"`
	Phone        string             `bson:"phone" json:"phone"`
	Address      string             `bson:"address" json:"address"`
	Items        []OrderItem        `bson:"items" json:"items"`
	Subtotal     int                `bson:"subtotal" json:"subtotal"`
	DeliveryFee  int                `bson:"delivery_fee" json:"delivery_fee"`
	Total        int                `bson:"total" json:"total"`
	Status       string             `bson:"status" json:"status"`
	CreatedAt    time.Time          `bson:"created_at" json:"created_at"`
	ServedBy     string             `bson:"served_by" json:"served_by"`
}

var (
	orders   *mongo.Collection
	hostname string
)

// Status moves automatically with time so the demo shows live order tracking.
func statusFor(created time.Time) string {
	age := time.Since(created)
	switch {
	case age < 30*time.Second:
		return "PLACED"
	case age < 60*time.Second:
		return "PREPARING"
	case age < 90*time.Second:
		return "OUT_FOR_DELIVERY"
	default:
		return "DELIVERED"
	}
}

func writeJSON(w http.ResponseWriter, code int, v interface{}) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("X-Served-By", hostname)
	w.WriteHeader(code)
	json.NewEncoder(w).Encode(v)
}

func cors(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		if r.Method == http.MethodOptions {
			return
		}
		next(w, r)
	}
}

func connect(uri string) *mongo.Client {
	for i := 1; i <= 30; i++ {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		client, err := mongo.Connect(ctx, options.Client().ApplyURI(uri))
		if err == nil {
			if err = client.Ping(ctx, nil); err == nil {
				cancel()
				log.Printf("connected to MongoDB at %s", uri)
				return client
			}
		}
		cancel()
		log.Printf("MongoDB not ready (attempt %d/30): %v", i, err)
		time.Sleep(2 * time.Second)
	}
	log.Fatal("could not connect to MongoDB")
	return nil
}

func findItem(id string) (MenuItem, bool) {
	for _, m := range menu {
		if m.ID == id {
			return m, true
		}
	}
	return MenuItem{}, false
}

func createOrder(w http.ResponseWriter, r *http.Request) {
	var in struct {
		CustomerName string `json:"customer_name"`
		Phone        string `json:"phone"`
		Address      string `json:"address"`
		Items        []struct {
			ItemID string `json:"item_id"`
			Qty    int    `json:"qty"`
		} `json:"items"`
	}
	if err := json.NewDecoder(r.Body).Decode(&in); err != nil || in.CustomerName == "" || in.Address == "" || len(in.Items) == 0 {
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "name, address and items are required"})
		return
	}

	o := Order{Items: []OrderItem{}}
	for _, it := range in.Items {
		m, ok := findItem(it.ItemID)
		if !ok || it.Qty < 1 || it.Qty > 20 {
			writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid item or quantity"})
			return
		}
		// price always comes from the server menu, never from the client
		o.Items = append(o.Items, OrderItem{ItemID: m.ID, Name: m.Name, Price: m.Price, Qty: it.Qty})
		o.Subtotal += m.Price * it.Qty
	}
	o.ID = primitive.NewObjectID()
	o.CustomerName = in.CustomerName
	o.Phone = in.Phone
	o.Address = in.Address
	o.DeliveryFee = deliveryFee
	o.Total = o.Subtotal + deliveryFee
	o.Status = "PLACED"
	o.CreatedAt = time.Now().UTC()
	o.ServedBy = hostname

	ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
	defer cancel()
	if _, err := orders.InsertOne(ctx, o); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "db insert failed"})
		return
	}
	writeJSON(w, http.StatusCreated, o)
}

func listOrders(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
	defer cancel()
	opts := options.Find().SetSort(bson.D{{Key: "created_at", Value: -1}}).SetLimit(50)
	cur, err := orders.Find(ctx, bson.D{}, opts)
	if err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "db read failed"})
		return
	}
	list := []Order{}
	if err := cur.All(ctx, &list); err != nil {
		writeJSON(w, http.StatusInternalServerError, map[string]string{"error": "db decode failed"})
		return
	}
	for i := range list {
		list[i].Status = statusFor(list[i].CreatedAt)
		if list[i].Items == nil {
			list[i].Items = []OrderItem{}
		}
	}
	writeJSON(w, http.StatusOK, list)
}

func main() {
	hostname, _ = os.Hostname()
	uri := os.Getenv("MONGO_URI")
	if uri == "" {
		uri = "mongodb://mongodb:27017"
	}
	client := connect(uri)
	orders = client.Database("fooddelivery").Collection("orders")

	http.HandleFunc("/health", cors(func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok", "served_by": hostname})
	}))
	http.HandleFunc("/menu", cors(func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, menu)
	}))
	http.HandleFunc("/orders", cors(func(w http.ResponseWriter, r *http.Request) {
		switch r.Method {
		case http.MethodPost:
			createOrder(w, r)
		case http.MethodGet:
			listOrders(w, r)
		default:
			writeJSON(w, http.StatusMethodNotAllowed, map[string]string{"error": "method not allowed"})
		}
	}))

	log.Printf("backend %s listening on :8080", hostname)
	log.Fatal(http.ListenAndServe(":8080", nil))
}
