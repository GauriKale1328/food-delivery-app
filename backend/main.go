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

type Order struct {
	ID           primitive.ObjectID `bson:"_id,omitempty" json:"id"`
	CustomerName string             `bson:"customer_name" json:"customer_name"`
	Item         string             `bson:"item" json:"item"`
	Quantity     int                `bson:"quantity" json:"quantity"`
	Address      string             `bson:"address" json:"address"`
	Status       string             `bson:"status" json:"status"`
	CreatedAt    time.Time          `bson:"created_at" json:"created_at"`
	ServedBy     string             `bson:"served_by" json:"served_by"`
}

var (
	orders   *mongo.Collection
	hostname string
)

func cors(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("X-Served-By", hostname)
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

func main() {
	hostname, _ = os.Hostname()
	uri := os.Getenv("MONGO_URI")
	if uri == "" {
		uri = "mongodb://mongodb:27017"
	}
	client := connect(uri)
	orders = client.Database("fooddelivery").Collection("orders")

	http.HandleFunc("/health", cors(func(w http.ResponseWriter, r *http.Request) {
		json.NewEncoder(w).Encode(map[string]string{"status": "ok", "served_by": hostname})
	}))

	http.HandleFunc("/orders", cors(func(w http.ResponseWriter, r *http.Request) {
		ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
		defer cancel()

		switch r.Method {
		case http.MethodPost:
			var o Order
			if err := json.NewDecoder(r.Body).Decode(&o); err != nil || o.CustomerName == "" || o.Item == "" {
				http.Error(w, `{"error":"customer_name and item required"}`, http.StatusBadRequest)
				return
			}
			if o.Quantity < 1 {
				o.Quantity = 1
			}
			o.ID = primitive.NewObjectID()
			o.Status = "PLACED"
			o.CreatedAt = time.Now().UTC()
			o.ServedBy = hostname
			if _, err := orders.InsertOne(ctx, o); err != nil {
				http.Error(w, `{"error":"db insert failed"}`, http.StatusInternalServerError)
				return
			}
			w.WriteHeader(http.StatusCreated)
			json.NewEncoder(w).Encode(o)

		case http.MethodGet:
			cur, err := orders.Find(ctx, bson.M{}, options.Find().SetSort(bson.M{"created_at": -1}).SetLimit(50))
			if err != nil {
				http.Error(w, `{"error":"db read failed"}`, http.StatusInternalServerError)
				return
			}
			list := []Order{}
			if err := cur.All(ctx, &list); err != nil {
				http.Error(w, `{"error":"db decode failed"}`, http.StatusInternalServerError)
				return
			}
			json.NewEncoder(w).Encode(list)

		default:
			http.Error(w, `{"error":"method not allowed"}`, http.StatusMethodNotAllowed)
		}
	}))

	log.Printf("backend %s listening on :8080", hostname)
	log.Fatal(http.ListenAndServe(":8080", nil))
}
